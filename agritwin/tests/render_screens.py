"""Render worker screens at two common device sizes and inspect loaded images."""
import hashlib
import json
import os
import subprocess
import sys
import time
from pathlib import Path

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
os.environ.setdefault("QT_QUICK_BACKEND", "software")
from PySide6.QtCore import QObject, Slot, Property, QUrl
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine, QQmlComponent, QQmlExpression
from PySide6.QtQuick import QQuickItem, QQuickWindow

out = Path(sys.argv[1]); out.mkdir(parents=True, exist_ok=True)
app = QGuiApplication(sys.argv[:1]); engine = QQmlApplicationEngine()
engine.addImportPath(str(Path(__file__).parent / "qml_stubs"))
class Settings(QObject):
    @Slot(str, 'QVariant', result='QVariant')
    def value(self, key, default=None): return default
    @Slot(str, 'QVariant')
    def setValue(self, key, value): pass
settings_obj=Settings(); engine.rootContext().setContextProperty('settings', settings_obj)
class PositionSource(QObject):
    positionInformation = Property('QVariant', lambda self: {'latitudeValid':True,'longitudeValid':True,'latitude':12.0,'longitude':77.0,'haccValid':True,'hacc':5,'altitudeValid':True,'altitude':820,'speedValid':True,'speed':0.2,'directionValid':True,'direction':90,'satellitesInUseValid':True,'satellitesInUse':12})
position_source=PositionSource()
rootdir = Path(__file__).parents[1] / 'plugins/agritwin_home'
graphite = QQmlComponent(engine, QUrl.fromLocalFile(str(rootdir / 'Graphite.qml'))).create()
payload = {"updated_at":"2026-12-12T09:00:00Z","divisions":[{"assignment":"ASN-9","division":"SURVEY-R1-DIV01","division_label":"Cluster 3 (B02, 16th Cross, 78 plants)","farm":"Test farm","due":None,"status":"Assigned","forms":["disease_verification_agritwin_x","pest_scouting_agritwin_x","plant_health_agritwin_x"],"qfield_project_id":"cb9a5ce9-6538-44ef-b323-d1bae6b06dfa"}],"projects":["cb9a5ce9-6538-44ef-b323-d1bae6b06dfa"]}
script = "const fs=require('fs'),vm=require('vm'),payload=JSON.parse(process.argv[2]);let s=fs.readFileSync(process.argv[1],'utf8').replace(/^\\.pragma library\\s*/m,'');let c={};vm.runInNewContext(s+';this.out=divisionsView('+JSON.stringify(payload)+',\"2026-12-12T09:00:00Z\")',c);process.stdout.write(JSON.stringify(c.out));"
real_divisions = json.loads(subprocess.check_output(['node','-e',script,str(rootdir/'logic.js'),json.dumps(payload)],text=True))
feature = {'type':'Feature','properties':{'division':'SURVEY-R1-DIV01','division_id':'SURVEY-R1-DIV01','assignment':'ASN-9','status':'Assigned','label':payload['divisions'][0]['division_label'],'forms':payload['divisions'][0]['forms'],'plants':[{'id':'P-01','lat':12.0,'lon':77.0,'r':8,'done':True},{'id':'P-02','lat':12.0001,'lon':77.0001,'r':8,'done':False},{'id':'P-03','lat':12.01,'lon':77.01,'r':8,'done':False},{'id':'P-04','lat':12.02,'lon':77.02,'r':8,'done':False}],'form_layers':['disease_verification']},'geometry':{'type':'Polygon','coordinates':[[[77,12],[77.001,12],[77.001,12.001],[77,12.001],[77,12]]]}}
plants=[{'id':'P-01','distance_m':3,'radius_m':8,'bearing':15,'done':True},{'id':'P-02','distance_m':6,'radius_m':8,'bearing':130,'done':False},{'id':'P-03','distance_m':18,'radius_m':8,'bearing':225,'done':False},{'id':'P-04','distance_m':35,'radius_m':8,'bearing':310,'done':False}]
base_division=real_divisions[0]
base_division.update({'done_count':1,'total_count':4})
cases = {
 'signin': ('SignInScreen.qml',{}), 'signin_error':('SignInScreen.qml',{'errorText':'No connection. Check your signal and try again.'}),
 'today_empty':('TodayScreen.qml',{'divisions':[],'workerName':'Asha Rao'}),
 'today_data':('TodayScreen.qml',{'divisions':real_divisions,'workerName':'Asha Rao','active':base_division,'plantsToday':2,'queueCount':1}),
 'today_error':('TodayScreen.qml',{'divisions':[],'workerName':'Asha Rao','errorText':'Could not load your assignments. Check your connection and try again.'}),
 'map_division':('DivisionMapScreen.qml',{'selected':feature,'divisions':[feature],'ready':True,'statusText':'Ready · recording enabled','positionSource':position_source,'plants':plants,'formLayers':[{'id':'disease_verification','name':'Disease verification'}],'positionRows':[{'label':'LAT / LON','value':'12.00000, 77.00000'},{'label':'ACCURACY','value':'5 m'}],'currentFix':{'lat':12.0,'lon':77.0},'doneCount':1,'totalCount':4,'nearbyCount':2}),
 'map_no_division':('DivisionMapScreen.qml',{'selected':None,'divisions':[],'ready':False,'plants':[],'positionRows':[],'currentFix':{'lat':12.0,'lon':77.0}}),
 'position_collapsed':('DivisionMapScreen.qml',{'selected':feature,'divisions':[feature],'ready':True,'statusText':'Allow location to continue','positionSource':position_source,'plants':plants,'positionCollapsed':True,'positionRows':[],'currentFix':{'lat':12.0,'lon':77.0},'doneCount':1,'totalCount':4,'nearbyCount':2}),
 'pick':('DivisionMapScreen.qml',{'selected':feature,'divisions':[feature],'ready':True,'statusText':'Ready · recording enabled','positionSource':position_source,'plants':plants,'chosenPlant':plants[2],'plantGateOpen':False,'pickerOpen':True,'pickerReasonShown':True,'formLayers':[{'id':'disease_verification','name':'Disease verification'}],'currentFix':{'lat':12.0,'lon':77.0},'doneCount':1,'totalCount':4,'nearbyCount':2}),
 'plant_picker_component':('PlantPicker.qml',{'plants':plants,'chosen':plants[2],'gateOpen':False,'reasonShown':True,'formLayers':[{'id':'disease_verification','name':'Disease verification'}],'currentFix':{'lat':12.0,'lon':77.0}}),
 'sent_back':('SentBackScreen.qml',{'records':[{'form':'Disease verification','plant_id':'P-02','reason':'Please recheck the leaf sample.','recorded_at':'Today'}]}),
 'sync_empty':('SyncScreen.qml',{'queue':[],'online':True}),
 'sync_waiting':('SyncScreen.qml',{'queue':[{'lat':12.34567,'lon':76.54321},{'lat':12.34568,'lon':76.54322}],'online':True}),
 'me':('MeScreen.qml',{'name':'Asha Rao','username':'asha.rao','farm':'Test farm'}),
 'me_bottom':('MeScreen.qml',{'name':'Asha Rao','username':'asha.rao','farm':'Test farm','scrollToBottom':True}),
 'web_only':('WebOnlyScreen.qml',{}),
 'bottom_nav':('BottomNav.qml',{'current':'today','light':True}),
 'sync_chip':('SyncChip.qml',{'waiting':2}),
 'tool_group':('ToolGroup.qml',{'items':['GPS & position details','Layers & legend','Measure','Navigate to a point','Bookmarks','Tracking','Snapping & drawing aids','Search','Settings','Message log'],'groupTitle':'TOOLS'}),
}
flow_guides = [
 {'state':1,'headline':'No work assigned yet','line':'Your supervisor will assign your next division','primary':'Refresh','secondary':''},
 {'state':2,'headline':'New work: Cluster 2','line':'Due 31 Dec, 144 plants, 900 m north-east','primary':'Start','secondary':'Later'},
 {'state':3,'headline':'Preparing Cluster 2','line':'Downloading map 42%','primary':'','secondary':'Retry'},
 {'state':4,'headline':'Turn on location','line':'AgriTwin needs your location to guide you to your division','primary':'Allow location','secondary':''},
 {'state':5,'headline':'Finding your location','line':'Stand in the open for a clear signal','primary':'','secondary':'Show division'},
 {'state':6,'headline':'Go to Cluster 2','line':'1.2 km north-east; Recording opens when you arrive','primary':'Directions','secondary':'Show division'},
 {'state':7,'headline':'You are at Cluster 2','line':'Improving GPS: ±40 m, needs ±25 m','primary':'','secondary':''},
 {'state':8,'headline':'Choose a tree','line':'142 of 144 left, nearest B01-P0017, 8 m','primary':'Go to nearest tree','secondary':"I'm done"},
 {'state':9,'headline':'Walk to B01-P0017','line':'12 m north-east','primary':'','secondary':'Change tree'},
 {'state':10,'headline':'B01-P0017','line':'Choose a form','primary':'Choose a form','secondary':'Change tree'},
 {'state':11,'headline':'QField form','line':'','primary':'Save','secondary':''},
 {'state':12,'headline':'B01-P0017 recorded','line':'Sent','primary':'Next tree: B01-P0018, 4 m','secondary':'Add another form'},
 {'state':13,'headline':'Recording in Cluster 2','line':'Choose a form','primary':'Choose a form','secondary':"I'm done"},
 {'state':14,'headline':'You left Cluster 2','line':'Recording is paused. 180 m south','primary':'Directions','secondary':'Show division'},
 {'state':15,'headline':'GPS signal lost','line':'Your open form is safe. Waiting for signal','primary':'','secondary':''},
 {'state':16,'headline':'Finish Cluster 2?','line':'12 trees are not recorded','primary':'Yes, finish','secondary':'Keep working'}
]
for index, guide in enumerate(flow_guides, 1):
    cases[f'flow_{index:02d}'] = ('DivisionMapScreen.qml', {'selected':feature,'divisions':[feature], 'guide':guide,
      'ready':bool(guide['state'] in (8,9,10,11,12,13)), 'positionSource':position_source,'plants':plants,
      'positionRows':[],'currentFix':{'lat':12.0,'lon':77.0},'doneCount':1,'totalCount':4,'nearbyCount':2})
sizes=[(412,892),(360,740)]
dpr = app.primaryScreen().devicePixelRatio()
engine.rootContext().setContextProperty('agritwinBuild', True)
warnings=[]; engine.warnings.connect(lambda ws:warnings.extend(w.toString() for w in ws))
failures=[]; hashes={}; rendered=[]
def render(name,qml,props,w,h):
    win=QQuickWindow(); win.resize(w,h); win.setColor('#202528')
    comp=QQmlComponent(engine,QUrl.fromLocalFile(str(rootdir/qml)))
    if comp.isError(): raise RuntimeError('\n'.join(e.toString() for e in comp.errors()))
    initial={'graphite':graphite,'visible':True,'width':w,'height':h,'safeTop':36,'safeBottom':24,**props}
    initial.pop('scrollToBottom',None)
    obj=comp.createWithInitialProperties(initial,engine.rootContext())
    if obj is None: raise RuntimeError(qml+': '+'; '.join(e.toString() for e in comp.errors()))
    if name == 'position_collapsed': obj.setProperty('positionCollapsed', True)
    obj.setParentItem(win.contentItem()); win.show()
    for _ in range(8): app.processEvents(); time.sleep(.025)
    if name == 'pick':
        picker=obj.findChild(QObject,'plantPicker')
        sheet=obj.findChild(QObject,'plantPickerSheet')
        if picker:
            picker.setProperty('reasonShown',True)
        if sheet:
            reason=sheet.findChild(QObject,'outsideReasonField')
            if reason: reason.setProperty('text','Plant lies outside the mapped range.')
            sheet.setProperty('contentY',max(0,sheet.property('contentHeight')-sheet.property('height')))
        app.processEvents()
    if props.get('scrollToBottom'):
        for child in obj.findChildren(QObject):
            if child.metaObject().className().startswith('QQuickFlickable'):
                child.setProperty('contentY', max(0, child.property('contentHeight')-child.property('height')))
        app.processEvents()
    dpr_suffix = '_2x' if dpr >= 1.9 else ''
    path=out/f'{name}{dpr_suffix}_{w}x{h}.png'
    image=win.grabWindow()
    if not image.save(str(path)): failures.append('screenshot failed: '+path.name)
    if name.startswith('flow_') and (w,h)==(412,892): image.save(str(out/(name+'.png')))
    if name == 'map_division':
        finish = obj.findChild(QObject, 'finishDivisionButton')
        if finish is None:
            failures.append(path.name + ': finish button missing')
        else:
            center = finish.mapToItem(win.contentItem(), finish.width() / 2, finish.height() / 2)
            cx, cy = round(center.x() * dpr), round(center.y() * dpr)
            light = 0
            for y in range(max(0, cy - round(12 * dpr)), min(image.height(), cy + round(13 * dpr))):
                for x in range(max(0, cx - round(12 * dpr)), min(image.width(), cx + round(13 * dpr))):
                    color = image.pixelColor(x, y)
                    if color.red() > 190 and color.green() > 190 and color.blue() > 190:
                        light += 1
            if light < 4: failures.append(path.name + ': finish icon has no light pixels near its center')
    hashes[path.name]=hashlib.sha256(path.read_bytes()).hexdigest(); rendered.append(path)
    if name == 'today_data' and dpr >= 1.9 and (w,h) == (360,740):
        image.save(str(out/'today_data_2x.png'))
    stack=[obj]
    while stack:
        item=stack.pop()
        if isinstance(item,QQuickItem):
            if item.isVisible() and item.width()>0:
                right=item.mapToItem(win.contentItem(),item.width(),0).x()
                if right>w+1: failures.append(f'{path.name}: right edge overflow {right:.1f}')
            cls=item.metaObject().className()
            if 'Image' in cls:
                expression=QQmlExpression(engine.rootContext(),item,'status === Image.Error')
                if expression.evaluate()[0]: failures.append(f'{path.name}: image load error at {item.property("source")}')
            stack.extend(item.childItems())
    obj.deleteLater(); win.close(); app.processEvents()
for name,(qml,props) in cases.items():
    for w,h in sizes: render(name,qml,props,w,h)
for a,b in [('sync_empty','sync_waiting'),('today_empty','today_data'),('today_error','today_empty'),('map_division','map_no_division'),('signin','signin_error'),('me','me_bottom')]:
    for size in sizes:
        suffix = '_2x' if dpr >= 1.9 else ''
        an=f'{a}{suffix}_{size[0]}x{size[1]}.png'; bn=f'{b}{suffix}_{size[0]}x{size[1]}.png'
        if hashes.get(an)==hashes.get(bn): failures.append(f'cases should differ but match: {an} and {bn}')
for failure in failures: print('RENDER CHECK FAILED:',failure)
print(f'Rendered {len(rendered)} images to {out}')
if failures: sys.exit(1)
