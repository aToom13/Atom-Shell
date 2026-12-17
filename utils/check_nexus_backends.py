#!/usr/bin/env python3
"""Exercise real QML backend functions with recorded commands; no system changes."""
import json
from pathlib import Path
import re
import subprocess

shell = Path(__file__).resolve().parent.parent

def methods(path, names):
    text = (shell/path).read_text()
    found = []
    for name in names:
        match = re.search(r"    function " + name + r"\(.*?\n    }", text, re.S)
        assert match, (path, name)
        header, body = match.group().split("{", 1)
        header = re.sub(r":\s*(?:list<\w+>|var|string|int|bool|real|void)", "", header)
        found.append(header + "{" + body)
    return "\n".join(found)

cases = []
cases.append((methods("services/Nmcli.qml", ["connectWireless", "addHiddenNetwork"]), r'''
const calls=[];
Object.assign(root, {
 nmcliCommandDevice:"device", nmcliCommandWifi:"wifi", nmcliCommandConnection:"connection",
 connectionParamPassword:"password", connectionParamType:"type", deviceTypeWifi:"wifi",
 connectionParamConName:"con-name", connectionParamIfname:"ifname", connectionParamSsid:"ssid",
 connectionParamHidden:"802-11-wireless.hidden", keyMgmtWpaPsk:"wpa-psk",
 securityKeyMgmt:"802-11-wireless-security.key-mgmt", securityPsk:"802-11-wireless-security.psk",
 pendingConnection:null, loadSavedConnections:()=>{}, activateConnection:(_, cb)=>cb({success:false}),
 executeCommand:(args, cb)=>{calls.push(args);cb({success:true});}
});
connectWireless("Saved network", "secret123", "AA:BB:CC:DD:EE:FF", null, 0);
assert.deepEqual(calls, [["device","wifi","connect","AA:BB:CC:DD:EE:FF","password","secret123"]]);
calls.length=0;
let result;
addHiddenNetwork("Saved network", "secret123", "sae", true, value=>result=value);
assert.equal(result.success,false);
assert.equal(calls[0][0],"connection");
assert.equal(calls[0][1],"add");
assert.notEqual(calls[0][5],"Saved network");
assert(calls[0].includes("sae"));
assert.deepEqual(calls[1],["connection","delete","id",calls[0][5]]);
'''))
cases.append((methods("utils/NetworkConnection.qml", ["handleConnect"]), r'''
let requested=0;
root.connectToNetwork=()=>requested++;
Nmcli={active:{ssid:"Current"},disconnectFromNetwork:()=>{throw Error("premature disconnect");}};
handleConnect({ssid:"Other"},null,()=>{});
assert.equal(requested,1);
'''))
cases.append((methods("services/VPN.qml", ["generateId", "buildProviderObject", "writeProviders", "providerIdAt", "addProvider", "ensureInstalledProton", "updateProvider", "setActiveProvider", "connectProvider", "finishProviderSwitch", "parseProtonStatus"]), r'''
const config={provider:[{id:"old",name:"wireguard",interface:"wg0"}],selectedProvider:"old"};
GlobalConfig={utilities:{vpn:config}};
Object.assign(root,{selectedProvider:"old",connected:false,connecting:false,disconnecting:false,
 pendingSwitchProvider:"",pendingProviderUpdate:null,disconnect:()=>{root.disconnects++;},disconnects:0,
 applySelectedProvider:id=>{root.selectedProvider=id;},connect:()=>{root.connects++;},connects:0,
 openProton:()=>{root.opens++;},opens:0});
ensureInstalledProton();
ensureInstalledProton();
assert.equal(config.provider.length,2);
assert.equal(config.provider[0].id,"old");
setActiveProvider(1);
assert.equal(root.selectedProvider,config.provider[1].id);
const protonId=root.selectedProvider;
root.connected=true;
updateProvider(1,{name:"proton",displayName:"Renamed",interface:"proton0"});
assert.equal(root.disconnects,1);
assert.equal(config.provider[1].displayName,"Proton VPN");
root.connected=false;
root.status={state:"error"};
finishProviderSwitch();
assert.equal(config.provider[1].displayName,"Proton VPN");
root.status={state:"disconnected"};
finishProviderSwitch();
assert.equal(config.provider[1].displayName,"Renamed");
assert.equal(config.provider[1].id,protonId);
assert.equal(root.connects,1);
assert.equal(parseProtonStatus('{"state":"needs-auth","connected":false}').state,"needs-auth");
assert.equal(parseProtonStatus("broken").state,"error");
root.connects=0;
root.connected=false;
connectProvider(1);
assert.equal(root.opens,1);
assert.equal(root.connects,0,"Proton must open the official app instead of connecting blindly");
root.connected=true;
connectProvider(0);
assert.equal(root.disconnects,2,"switch must disconnect old VPN first");
assert.equal(root.connects,0,"switch must wait before connecting new VPN");
assert.equal(root.pendingSwitchProvider,"old");
root.connecting=true;
connectProvider(0);
assert.equal(root.disconnects,2);
root.connecting=false;
connectProvider(-1);
assert.equal(root.connects,0);
config.provider=[];
ensureInstalledProton();
assert.equal(config.provider.length,1);
assert.equal(config.provider[0].name,"proton");
assert.equal(config.provider[0].interface,"proton0");
assert.equal(root.connects,0,"discovery must not connect automatically");
'''))
cases.append((methods("services/VPN.qml", ["openProton", "connect", "disconnect"]), r'''
let opens=0;
root.providerName="proton";
Quickshell={execDetached:argv=>{assert.deepEqual(argv,["protonvpn-app"]);opens++;}};
root.connected=false;
connect();
root.connected=true;
disconnect();
assert.equal(opens,2,"Both Proton controls must delegate to the official app");
assert.equal(root.connectPending,undefined,"Opening the app must not fake a connection");
'''))
for path, name in [("modules/nexus/pages/network/AddVpnPage.qml","splitCmd"),
                   ("modules/nexus/pages/panels/LauncherPanel.qml","commandToText")]:
    cases.append((methods(path,[name]), f'''
const original=["python3","-c","import json,sys; print(json.dumps(sys.argv[1:]))","hello world","a\'b","$HOME","; false"];
const command={name}(original);
const result=require("node:child_process").spawnSync("sh",["-c",command],{{encoding:"utf8"}});
assert.equal(result.status,0,result.stderr);
assert.deepEqual(JSON.parse(result.stdout),original.slice(3));
'''))
cases.append((methods("modules/nexus/pages/ServicesPage.qml",["activeVpnProvider","setVpnProvider"]), r'''
GlobalConfig={utilities:{vpn:{enabled:false,provider:[{id:"old",name:"wireguard"}]}}};
VPN={selectedProvider:"old",providerName:"wireguard",adapters:[{name:"proton",display:"Proton VPN"}],
 addProvider:value=>GlobalConfig.utilities.vpn.provider.push(value),setActiveProvider:index=>{VPN.selected=index;}};
assert.equal(activeVpnProvider(),"wireguard");
setVpnProvider("proton");
assert.equal(GlobalConfig.utilities.vpn.provider.length,2);
assert.equal(GlobalConfig.utilities.vpn.provider[1].displayName,"Proton VPN");
assert.equal(VPN.selected,1);
assert.equal(GlobalConfig.utilities.vpn.enabled,false);
'''))

cases.append((methods("services/Weather.qml", ["validCoordinates", "getWeatherUrl", "fetchCoordsFromCity", "reload"]), r'''
assert(validCoordinates("41.3,19.8"));
for (const value of ["91,0", "0,181", "0,", ",0", "NaN,0", "0,0&extra=1"])
 assert(!validCoordinates(value),value);
let callback, requests=0;
GlobalConfig={services:{weatherLocation:"Unknown town"}};
Requests={get:(_,done)=>{requests++;callback=done;}};
Qt.locale=()=>({name:"en_US"});
root.fixCityName=value=>value;
fetchCoordsFromCity("Unknown town");
callback('{"results":[]}');
assert.equal(requests,1,"unknown city must not retry recursively");
assert.equal(root.error,"City not found");
root.loc="41.3,19.8";
GlobalConfig.services.weatherLocation="New town";
callback('{"results":[{"latitude":0,"longitude":0,"name":"Old town"}]}');
assert.equal(root.loc,"41.3,19.8","stale geocoding overwrote new location");
GlobalConfig.services.weatherLocation="";
root.configuredLocation="New town";
root.timer={elapsed:()=>0};
root.ipApiRequestPending=false;
root.ipApiBlockedUntil=0;
reload();
assert.equal(root.loc,"");
assert.equal(requests,2,"clearing a manual location must request auto detection immediately");
'''))

cases.append((methods("modules/ClipboardPanel.qml", ["readResult"]), r'''
assert.equal(readResult("", "list"),null);
assert.equal(readResult("[null]", "list"),null);
assert.equal(readResult('{"id":5}', "pin"),null);
assert.equal(readResult('{"pinned":true,"text":7}', "preview"),null);
assert.equal(readResult('[{"id":"h:1","title":"sample","kind":"text"}]', "list")[0].title,"sample");
assert.equal(readResult('{"pinned":false}', "preview").pinned,false);
'''))

cases.append((methods("utils/Strings.qml", ["testRegexList"]), r'''
root._regexCache={};
assert.equal(testRegexList(["^[$","app.desktop"],"app.desktop"),true);
assert.equal(testRegexList(["^[$"],"other"),false);
assert.equal(testRegexList(["^app[0-9]+$"],"app7"),true);
'''))
cases.append((methods("modules/nexus/pages/DisplayPage.qml", ["acceptState", "nudge"]), r'''
Object.assign(root,{busy:false, draft:[], transaction:{phase:"idle"}, pending:false, selectedName:"keep"});
nudge("removed",1,1);
assert.equal(root.selectedName,"keep");
acceptState({phase:"pending"});
assert.equal(root.transaction.phase,"idle");
assert(root.error);
acceptState({phase:"pending",token:"test",deadline:100});
assert.equal(root.transaction.phase,"pending");
'''))
cases.append((methods("modules/nexus/Pages.qml", ["loadPage"]), r'''
let calls=[],removed=0;
Object.assign(root,{loadRevision:0,currentItem:null,container:{},nState:{currentPageIdx:0},
 PageRegistry:{shortcutsPageIndex:8},Component:{Ready:1},
 PageCompRegistry:{pageComps:[],placeholderComp:{incubateObject(){
   const inc={status:0,object:{anchors:{},destroy(){removed++;}}};
   calls.push(inc);return inc;
 }}}});
loadPage(0);
root.nState.currentPageIdx=1;
loadPage(1);
calls[1].onStatusChanged(1);
calls[0].onStatusChanged(1);
assert.equal(root.currentItem,calls[1].object);
assert.equal(removed,1);
'''))

cases.append((methods("modules/nexus/pages/PluginsPage.qml", ["refresh", "setDynamicSetting", "rebuildRepository"]), r'''
Object.assign(root,{busy:true, Paths:{configHome:"/test config"},pluginSettingsAction:{},
 liveProc:{},pmProc:{},compatibilityProc:{},pluginSettingsProc:{},runManagement:(_,cmd)=>root.cmd=cmd});
refresh();
setDynamicSetting("threshold", 4);
assert(!liveProc.running && !pluginSettingsAction.running);
root.busy=false;
refresh();
assert(liveProc.running && pmProc.running && compatibilityProc.running && pluginSettingsProc.running);
qsTr=()=>({arg:()=>""});
rebuildRepository("a b");
assert.deepEqual(cmd.slice(-2),["/test config/hypr/scripts/manage-hyprpm.sh","a b"]);
'''))

cases.append((methods("modules/nexus/pages/UpdatesPage.qml", ["replaceSource", "setSelected", "selectVisible"]), r'''
Object.assign(root,{archSelected:true, updates:[]});
replaceSource("repo",[{source:"repo",id:"a"}]);
setSelected("repo","a",false);
replaceSource("repo",[]);
replaceSource("aur",[{source:"aur",id:"b"}]);
replaceSource("repo",[{source:"repo",id:"c"}]);
assert(updates.every(item=>!item.selected));
visibleUpdates=[updates[0]];
selectVisible(true);
assert(archSelected && updates.every(item=>item.selected));
'''))
cases.append((methods("services/UpdateRunner.qml", ["stop"]), r'''
Object.assign(root,{running:true,stopping:false,activeUnit:"test-unit",stopper:{}});
stop();
assert.deepEqual(stopper.command,["systemctl","--user","stop","test-unit"]);
assert(stopper.running);
stopping=true;
activeUnit="other";
stop();
assert.equal(stopper.command[3],"test-unit");
'''))

runner = r'''
const vm=require("node:vm"), assert=require("node:assert/strict");
for(const [source,test] of CASES) {
 const context={assert,require,console,qsTr:value=>value,
  Qt:{callLater:fn=>fn()},disconnectProc:{running:false},
  connectionCheckTimer:{start(){}},immediateCheckTimer:{start(){},checkCount:0}};
 context.root=context;
 vm.runInNewContext(source+"\n"+test,context);
}
console.log("NEXUS_BACKENDS_PASS");
'''.replace("CASES",json.dumps(cases))
subprocess.run(["node","-e",runner],check=True)
