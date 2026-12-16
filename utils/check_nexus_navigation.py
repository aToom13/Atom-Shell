#!/usr/bin/env python3
"""Exercise real Nexus transitions; previews stay on workspace 3."""
import json, os, subprocess, tempfile, time
from pathlib import Path
shell=Path(__file__).resolve().parent.parent
qml='''import QtQuick
import Quickshell
import Caelestia.Config
import qs.services
import qs.modules.nexus as Nexus
ShellRoot {
 id: root
 settings.watchFiles: false
 property int stage: 0
 property var appList
 Item { id: fontA; Tokens.screen: "nexus-check" }
 Item { id: fontB; Tokens.screen: "nexus-check" }
 Item { id: fontC; Tokens.screen: "nexus-other" }
 function find(item, predicate) {
  if(predicate(item))return item;
  for(const child of item.children ?? []){const result=find(child,predicate);if(result)return result;}
  return null;
 }
 function check(ok,message){if(!ok)throw Error(message);}
 FloatingWindow {
  id: window
  title: "Atom Shell verification";visible:true;implicitWidth:1200;implicitHeight:850;color:"#141a1c"
  contentItem.Config.screen: screen.name
  contentItem.Tokens.screen: screen.name
  Nexus.Nexus {id:nexus;anchors.fill:parent;nState.screen:window.screen;nState.isWindow:true;nState.currentPageIdx:11}
 }
 Timer {id:advance;interval:1300;running:true;repeat:true
  onTriggered:{try{console.log("PROOF_STAGE",root.stage);
   if(root.stage===0){
    root.check(fontA.Tokens.font===fontB.Tokens.font,"Font tokens are recreated per item");
    root.check(fontA.Tokens.font!==fontC.Tokens.font,"Monitor font overrides are shared");
    const fontConfig=Config.forScreen("nexus-check").appearance.font;
    fontConfig.scale=1;
    const size=fontA.Tokens.font.body.small.pointSize;
    fontConfig.scale=2;
    root.check(fontB.Tokens.font.body.small.pointSize===size*2,"Shared font does not update");
    fontA.Tokens.screen="nexus-other";
    root.check(fontA.Tokens.font===fontC.Tokens.font,"Moving between screens retains old font");
    root.check(VPN.providers.some(provider=>provider.name==="proton"),"Installed Proton not discovered automatically");
    root.check(GlobalConfig.utilities.vpn.provider.length===2,"Discovery lost or duplicated providers");
    const page=root.find(nexus,item=>item.vpnValues!==undefined);
    root.check(page?.vpnValues.includes("proton"),"Proton provider missing");
    root.check(page.activeVpnProvider()==="wireguard","Disconnected selection lost");
    page.setVpnProvider("proton");
    root.check(GlobalConfig.utilities.vpn.provider.length===2,"Provider list overwritten");
   }else if(root.stage===1){
    root.check(VPN.providerName==="proton"&&!VPN.connected,"Proton selection or false connected state");
    root.check(VPN.status.state!=="error",VPN.status.reason);
    nexus.nState.currentPageIdx=2;

   }else if(root.stage===2){
    const providers=root.find(nexus,item=>item.objectName==="vpnProviders");
    root.check(providers?.list.count===2,"Installed Proton missing from Network VPN list");
    providers.list.forceLayout();
    const button=root.find(nexus,item=>item.objectName==="vpnConnect-proton");
    root.check(button&&!button.disabled,"Proton must be usable without Add VPN");
    root.check(button.text==="Open Proton VPN"&&button.icon==="open_in_new","Proton must advertise the official app");
    nexus.nState.openSubPage(4);
   }else if(root.stage===3){
    const editor=root.find(nexus,item=>item.providerNames!==undefined);
    root.check(editor?.providerNames.includes("proton"),"Proton missing from provider editor");
    nexus.nState.currentPageIdx=7;
   }else if(root.stage===4){
    const page=root.find(nexus,item=>item.hyprPmAvailable!==undefined);
    root.check(page&&!page.refreshing,"Plugin refresh stuck");
    root.check(!page.hyprPmAvailable&&!page.runtimeReady,"Missing HyprPM reported ready");
    nexus.nState.currentPageIdx=10;
   }else if(root.stage===5){
    nexus.nState.openSubPage(1);
   }else if(root.stage===6){
    const search=root.find(nexus,item=>item.placeholderText!==undefined&&item.trailingIconClickable===true);
    root.check(search,"App search missing");
    search.text="dolphin";root.check(search.trailingIcon==="close","Clear control missing");
    search.trailingIconClicked();root.check(search.text==="","Clear control does not clear");
    root.appList=root.find(nexus,item=>item.objectName==="appsList");
    root.check(root.appList?.count>0,"App list missing");
    root.appList.positionViewAtEnd();
   }else if(root.stage===7){
    root.check(root.appList.itemAtIndex(root.appList.count-1),"Cannot scroll to final app");
    nexus.nState.currentPageIdx=11;
   }else if(root.stage===8){
    const page=root.find(nexus,item=>item.vpnValues!==undefined);
    page.flickable.contentY=page.flickable.contentHeight-page.flickable.height+page.flickable.bottomMargin;
    console.log("NEXUS_UI_PROOF_PASS");advance.stop();Qt.quit();
   }
   root.stage++;
  }catch(error){console.error("NEXUS_UI_PROOF_FAIL",error);Qt.quit();}}
 }
}'''
subprocess.run(['hyprctl','eval','return hl.window_rule({match={title="^Atom Shell verification$"},workspace="3 silent",float=true})'],check=True,capture_output=True)
with tempfile.TemporaryDirectory(prefix='nexus-ui-proof-') as directory:
 base=Path(directory)
 config=base/'config/caelestia';config.mkdir(parents=True)
 seed=json.loads((Path.home()/'.config/caelestia/shell.json').read_text())
 seed.setdefault('utilities',{})['vpn']={'enabled':False,'selectedProvider':'existing','provider':[{'id':'existing','name':'wireguard','interface':'verification-absent','displayName':'Existing provider'}]}
 (config/'shell.json').write_text(json.dumps(seed))
 (config/'language.json').write_text('{"language":"en"}')
 # Preserve read-only theme assets while isolating all settings writes.
 (base/'state/caelestia').mkdir(parents=True)
 for name in ['scheme.json','wallpaper']:
  (base/'state/caelestia'/name).symlink_to(Path.home()/'.local/state/caelestia'/name)
 env=dict(os.environ,XDG_CONFIG_HOME=str(base/'config'),XDG_STATE_HOME=str(base/'state'))
 fd,filename=tempfile.mkstemp(prefix='NexusUiProof',suffix='.qml',dir=shell)
 try:
  with os.fdopen(fd,'w') as stream:stream.write(qml)
  proc=subprocess.Popen(['qs','--no-color','-p',filename],stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,env=env)
  for _ in range(40):
   clients=json.loads(subprocess.check_output(['hyprctl','clients','-j'],text=True))
   window=next((c for c in clients if c.get('title')=='Atom Shell verification'),None)
   if window:
    assert window['workspace']['id']==3
    print('PREVIEW_WORKSPACE 3',flush=True);break
   time.sleep(.05)
  try:output=proc.communicate(timeout=24)[0]
  except subprocess.TimeoutExpired as error:
   proc.kill(); proc.communicate()
   Path("/tmp/nexus-ui-proof.log").write_bytes(error.stdout or b"")
   raise
  Path('/tmp/nexus-ui-proof.log').write_text(output)
  print('RETURN_CODE',proc.returncode)
  print('\n'.join(line for line in output.splitlines() if 'PROOF_' in line))
  assert proc.returncode==0 and 'NEXUS_UI_PROOF_PASS' in output,output
  assert not any(error in output.split('NEXUS_UI_PROOF_PASS')[0] for error in ['ReferenceError','TypeError','Unable to assign','Cannot assign','PROOF_FAIL']),output
  saved=json.loads((config/'shell.json').read_text())['utilities']['vpn']
  assert len(saved['provider'])==2 and saved['selectedProvider']==saved['provider'][1]['id']
  assert saved['provider'][1]['name']=='proton' and not saved['enabled']
  print('PROTON_SELECTION_PERSISTED')
 finally:
  Path(filename).unlink(missing_ok=True)
  if 'proc' in locals() and proc.poll() is None:proc.kill();proc.wait(timeout=3)
