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
# Exercise the actual hover exit handler for both password and in-flight panels.
wrapper = (shell/"modules/bar/popouts/Wrapper.qml").read_text()
pinned = re.search(r"bool networkPinned: (.*?)\n\n", wrapper, re.S).group(1)
interactions = (shell/"modules/drawers/Interactions.qml").read_text()
leave = re.search(r"onContainsMouseChanged: (\{.*?\n    })", interactions, re.S).group(1).replace(" as StackView", "")
cases.append(("function leave() " + leave + "\nfunction pinned(){return " + pinned + ";}", r'''
Object.assign(root,{containsMouse:false, osdShortcutActive:true, dashboardShortcutActive:true,
 utilitiesShortcutActive:true,Config:{bar:{},sidebar:{}},bar:{closeTray(){}},Nmcli:{}});
for(const [name,busy,keep] of [["wirelesspassword",false,true],["network",true,true],
                               ["network",false,false],["battery",true,false]]){
 currentName=name;
 hasCurrent=true;
 Nmcli.pendingConnection=busy?{ssid:"mock"}:null;
 popouts={currentName,hasCurrent,networkPinned:pinned()};
 leave();
 assert.equal(popouts.hasCurrent,keep);
}
'''))
cases.append((methods("services/Nmcli.qml", [
    "fields", "parseNetworkOutput", "deduplicateNetworks", "detectPasswordRequired",
    "connectWireless", "activateConnection", "addHiddenNetwork", "setAutoconnect",
    "hasSavedProfile", "loadSavedConnections", "getNetworks", "rescanWifi"
]), r'''
const calls=[], responses=[];
Object.assign(root, {
 nmcliCommandConnection:"connection", connectionParamType:"type", deviceTypeWifi:"wifi",
 connectionParamConName:"con-name", connectionParamIfname:"ifname", connectionParamSsid:"ssid",
 connectionParamHidden:"802-11-wireless.hidden", keyMgmtWpaPsk:"wpa-psk",
 securityKeyMgmt:"802-11-wireless-security.key-mgmt", securityPsk:"802-11-wireless-security.psk",
 wirelessSsidField:"802-11-wireless.ssid",connectionTypeWireless:"802-11-wireless",connectionListFields:"UUID,TYPE",
 pendingConnection:null, savedProfiles:{}, savedConnectionSsids:[], profileRevision:0,
 refreshOnConnectionChange:()=>{},wifiEnabled:true,listRevision:0,networks:[],
 executeCommand:(args,cb,input)=>{calls.push([args,input]);responses.push(cb);}
});
const finish=(success,output="",error="")=>responses.shift()({success,output,error});
const scan=parseNetworkOutput("yes:12:2437:A\\:B\\\\C:00\\:11:WPA2\nno:95:5500:A\\:B\\\\C:00\\:22:WPA2\nno:50:2400:open:00\\:33:--\n");
assert.equal(scan[0].ssid,"A:B\\C");
assert.equal(scan[2].security,"");
assert.equal(deduplicateNetworks(scan)[0].bssid,"00:11");
loadSavedConnections(null);
finish(true,"mock:802-11-wireless\nother:ethernet\n");
finish(true,"802-11-wireless.ssid:A\\:B\\\\C\n802-11-wireless-security.key-mgmt:wpa-psk\n");
assert(hasSavedProfile(scan[0].ssid));
assert(!hasSavedProfile("a:b\\C"));
loadSavedConnections=()=>{};
calls.length=0;
let result;
const input="üSample1";
connectWireless("Other",input,"00:11",r=>result=r);
rescanWifi();
connectWireless("Other",input,"00:11",null);
assert.equal(calls.length,1);
assert.deepEqual(calls[0],[["--wait","30","--ask","device","wifi","connect","00:11"],input+"\n"]);
finish(false,"","Secrets were required, but not provided");
assert(result.needsPassword);
assert.equal(pendingConnection,null);
connectWireless(scan[0].ssid,input,scan[0].bssid,r=>result=r);
assert.deepEqual(calls[1],[["--wait","30","connection","up","uuid","mock","ap","00:11","passwd-file","/dev/stdin"],securityPsk+":"+input+"\n"]);
finish(true);
assert(result.success);
setAutoconnect(scan[0].ssid,false,null);
assert.deepEqual(calls[2][0],["connection","modify","uuid","mock","connection.autoconnect","no"]);
responses.shift();
calls.length=0;
addHiddenNetwork("Saved network",input,"sae",true,value=>result=value);
finish(true);
finish(false);
finish(true);
assert.equal(result.success,false);
assert(calls[0][0].includes("sae"));
assert(!calls.some(([args])=>args.includes(input)));
assert.deepEqual(calls[2][0],["connection","delete","id",calls[0][0][5]]);
assert.equal(pendingConnection,null);
calls.length=0;
getNetworks(null);
rescanWifi();
rescanWifi();
assert.equal(calls.length,2);
assert.equal(calls[1][0].slice(-1)[0],"yes");
finish(true);
assert(scanning,"stale cache response must not finish scan");
networks=[{ssid:"keep"}];
finish(false);
assert(!scanning && scanError && networks.length === 1);
'''))
cases.append((methods("utils/NetworkConnection.qml", ["handleConnect","passwordError","connectWithPassword"]), r'''
let saved=false, requested, calls=[], complete;
Nmcli={hasSavedProfile:()=>saved,findNetwork:()=>({security:"WPA2",bssid:"new"}),
 connectWireless:(ssid,password,bssid,cb)=>{calls.push([ssid,password,bssid]);complete=cb;}};
const ap={ssid:"Other",security:"WPA2",isSecure:true,bssid:"first"};
handleConnect(ap,target=>requested=target);
assert.equal(calls.length,0);
ap.ssid="changed";
assert.equal(requested.ssid,"Other");
connectWithPassword(requested,"12345678",()=>{});
assert.deepEqual(calls[0],["Other","12345678","new"]);
assert(passwordError("WPA2","short"));
assert(!passwordError("WPA2","01234567"));
assert(passwordError("WPA2","01234567\n"));
saved=true;
handleConnect(ap,target=>requested=target);
ap.ssid="gone";
complete({needsPassword:true});
assert.equal(requested.ssid,"changed");
saved=false;
for(const security of ["","OWE"])
 handleConnect({...ap,security,isSecure:!!security},()=>assert.fail("unexpected prompt"));
assert.equal(calls.length,4);
'''))
cases.append((methods("services/Nmcli.qml", ["fields"]) + "\n" +
              methods("modules/nexus/pages/network/SavedNetworksPage.qml", ["parseSavedWifi", "connectProfile"]), r'''
Nmcli={fields};
const entries=parseSavedWifi("Lab\\:A:one:802-11-wireless\nCable:skip:ethernet\nLab\\:A:two:wifi\n");
assert.deepEqual(entries.map(e=>[e.name,e.uuid]),[["Lab:A","one"],["Lab:A","two"]]);
let complete;
Nmcli={fields,savedSecurityFor:()=>"wpa-psk",connectWireless:(ssid,pw,ap,cb,uuid)=>{
 assert.equal(uuid,"two"); complete=cb;
}};
nState={subPageIdxStack:[6],openSubPage:i=>nState.subPageIdxStack.push(i)};
visible=true;
connectProfile("two","Lab:A");
complete({needsPassword:true});
assert.equal(nState.pendingPasswordNetwork.uuid,"two");
assert.deepEqual(nState.subPageIdxStack,[6,7]);
nState.subPageIdxStack=[];
complete({needsPassword:true});
assert.equal(nState.subPageIdxStack.length,0);
'''))
cases.append((methods("services/CaptivePortal.qml",["check","openLogin"]), r'''
let checks=[],opened=[];
Object.assign(root,{connected:true,device:"wifi-test",revision:0,
 Nmcli:{executeCommand:(argv,cb)=>{assert.equal(argv[4],"wifi-test"); checks.push(cb);}},
 Quickshell:{execDetached:args=>opened.push(args)}});
check();
check();
checks[1]({success:true,output:"2 (portal)\n0 (unknown)"});
checks[0]({success:true,output:"4 (full)"});
assert(available);
assert.equal(opened.length,0);
openLogin();
assert.deepEqual(opened[0],["xdg-open","http://network-test.debian.org/nm"]);
connected=false;
check();
openLogin();
assert(!available && opened.length===1);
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
  Qt:{callLater:fn=>fn()},disconnectProc:{running:false}};
 context.root=context;
 vm.runInNewContext(source+"\n"+test,context);
}
console.log("NEXUS_BACKENDS_PASS");
'''.replace("CASES",json.dumps(cases))
subprocess.run(["node","-e",runner],check=True)
