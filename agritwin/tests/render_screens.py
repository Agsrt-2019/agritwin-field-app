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
    positionInformation = Property('QVariant', lambda self: {'latitudeValid':True,'longitudeValid':True,'latitude':12.00654,'longitude':79.57097,'haccValid':True,'hacc':5,'altitudeValid':True,'altitude':820,'speedValid':True,'speed':0.2,'directionValid':True,'direction':90,'satellitesInUseValid':True,'satellitesInUse':12})
position_source=PositionSource()
class MapSettings(QObject):
    destinationCrs = Property(str, lambda self: 'EPSG:4326')
    mapUnitsPerPixel = Property(float, lambda self: self._map_units_per_pixel)
    def __init__(self): super().__init__(); self.width=412; self.height=892; self.center_lon=79.57097; self.center_lat=12.00654; self.extent=None; self._map_units_per_pixel=0.00001
    @Slot('QVariant')
    def setCenter(self, point): self.center_lon=float(point.property('x').toNumber()); self.center_lat=float(point.property('y').toNumber())
    @Slot('QVariant')
    def setExtent(self, extent):
        self.extent=extent
        try:
            points=list(extent)
            xs=[float(p.get('x',p.get('lon'))) if isinstance(p,dict) else float(p.property('x').toNumber()) for p in points]
            ys=[float(p.get('y',p.get('lat'))) if isinstance(p,dict) else float(p.property('y').toNumber()) for p in points]
            if xs and ys:
                self.center_lon=(min(xs)+max(xs))/2; self.center_lat=(min(ys)+max(ys))/2
                self._map_units_per_pixel=max((max(xs)-min(xs))/max(1,self.width-64),(max(ys)-min(ys))/max(1,self.height-360),0.000002)
        except (TypeError,ValueError,AttributeError): pass
    @Slot(float)
    def setZoomLevel(self, zoom): pass
    @Slot('QVariant', result='QVariant')
    def coordinateToScreen(self, p):
        scale = 1.0 / max(self._map_units_per_pixel, 0.000001)
        return {'x':self.width/2+(float(p.property('x').toNumber())-self.center_lon)*scale,'y':self.height/2-(float(p.property('y').toNumber())-self.center_lat)*scale}
class CrsUtils(QObject):
    @Slot(result=str)
    def wgs84Crs(self): return 'EPSG:4326'
crs_utils=CrsUtils()
rootdir = Path(__file__).parents[1] / 'plugins/agritwin_home'
graphite = QQmlComponent(engine, QUrl.fromLocalFile(str(rootdir / 'Graphite.qml'))).create()
payload = {"updated_at":"2026-12-12T09:00:00Z","divisions":[{"assignment":"ASN-9","division":"SURVEY-R1-DIV01","division_label":"Cluster 3 (B02, 16th Cross, 78 plants)","farm":"Test farm","due":None,"status":"Assigned","forms":["disease_verification_agritwin_x","pest_scouting_agritwin_x","plant_health_agritwin_x"],"qfield_project_id":"cb9a5ce9-6538-44ef-b323-d1bae6b06dfa"}],"projects":["cb9a5ce9-6538-44ef-b323-d1bae6b06dfa"]}
script = "const fs=require('fs'),vm=require('vm'),payload=JSON.parse(process.argv[2]);let s=fs.readFileSync(process.argv[1],'utf8').replace(/^\\.pragma library\\s*/m,'');let c={};vm.runInNewContext(s+';this.out=divisionsView('+JSON.stringify(payload)+',\"2026-12-12T09:00:00Z\")',c);process.stdout.write(JSON.stringify(c.out));"
real_divisions = json.loads(subprocess.check_output(['node','-e',script,str(rootdir/'logic.js'),json.dumps(payload)],text=True))
walk_path=Path(__file__).parent/'fixtures/walk.json'
walk_data=json.loads(walk_path.read_text())
walk_start=walk_data['path'][0]
walk_trees=[{'id':f'FRM-B01-P{i+1:04d}','lat':walk_data['tree']['lat']+((i//12)-5.5)*0.000090,'lon':walk_data['tree']['lon']+((i%12)-5.5)*0.000030,'r':3.4,'done':i==0} for i in range(144)]
feature = {'type':'Feature','properties':{'division':'SURVEY-R1-DIV01','division_id':'SURVEY-R1-DIV01','assignment':'ASN-9','status':'Assigned','label':payload['divisions'][0]['division_label'],'forms':payload['divisions'][0]['forms'],'plants':walk_trees,'form_layers':['disease_verification']},'geometry':{'type':'Polygon','coordinates':[[[walk_data['tree']['lon']-0.00032,walk_data['tree']['lat']-0.00018],[walk_data['tree']['lon']+0.00032,walk_data['tree']['lat']-0.00018],[walk_data['tree']['lon']+0.00032,walk_data['tree']['lat']+0.00018],[walk_data['tree']['lon']-0.00032,walk_data['tree']['lat']+0.00018],[walk_data['tree']['lon']-0.00032,walk_data['tree']['lat']-0.00018]]]}}
plants=[{'id':'P-01','distance_m':3,'radius_m':8,'bearing':15,'done':True},{'id':'P-02','distance_m':6,'radius_m':8,'bearing':130,'done':False},{'id':'P-03','distance_m':18,'radius_m':8,'bearing':225,'done':False},{'id':'P-04','distance_m':35,'radius_m':8,'bearing':310,'done':False}]
base_division=real_divisions[0]
base_division.update({'done_count':1,'total_count':4})
cases = {
 'signin': ('SignInScreen.qml',{}), 'signin_error':('SignInScreen.qml',{'errorText':'No connection. Check your signal and try again.'}),
 'today_empty':('TodayScreen.qml',{'divisions':[],'workerName':'Asha Rao'}),
 'today_data':('TodayScreen.qml',{'divisions':real_divisions,'workerName':'Asha Rao','active':base_division,'plantsToday':2,'queueCount':1}),
 'today_error':('TodayScreen.qml',{'divisions':[],'workerName':'Asha Rao','errorText':'Could not load your assignments. Check your connection and try again.'}),
 'map_division':('DivisionMapScreen.qml',{'selected':feature,'divisions':[feature],'guide':{'state':8,'headline':'Choose a tree','line':'142 of 144 left, nearest B01-P0017, 8 m','primary':'Go to nearest tree','secondary':"I'm done",'canRecord':True},'ready':True,'statusText':'Ready · recording enabled','positionSource':position_source,'plants':plants,'formLayers':[{'id':'disease_verification','name':'Disease verification'}],'positionRows':[{'label':'LAT / LON','value':'12.00000, 77.00000'},{'label':'ACCURACY','value':'5 m'}],'currentFix':{'lat':12.0,'lon':77.0},'doneCount':1,'totalCount':4,'nearbyCount':2}),
 'map_no_division':('DivisionMapScreen.qml',{'selected':None,'divisions':[],'guide':{'state':1,'headline':'No work assigned yet','line':'Your supervisor will assign your next division','primary':'Refresh','secondary':'','canRecord':False},'ready':False,'plants':[],'positionRows':[],'currentFix':{'lat':12.0,'lon':77.0}}),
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
 'map_buttons':('MapButtons.qml',{}),
 'tool_group':('ToolGroup.qml',{'items':['GPS & position details','Layers & legend','Measure','Navigate to a point','Bookmarks','Tracking','Snapping & drawing aids','Search','Settings','Message log'],'groupTitle':'TOOLS'}),
}
flow_inputs = [
 {'hasWork':False}, {'hasWork':True,'newWork':True,'division':'Cluster 2','due':'Due 31 Dec, 144 plants, 900 m NE'},
 {'hasWork':True,'loading':True,'division':'Cluster 2','download':'Downloading map 42%'},
 {'hasWork':True,'locationOff':True}, {'hasWork':True,'fix':False},
 {'hasWork':True,'fix':True,'distance':round(walk_start[2]),'direction':'south-west'},
 {'hasWork':True,'fix':True,'almost':True,'accuracy':40,'maxAccuracy':25},
 {'hasWork':True,'fix':True,'arrived':True,'plants':True,'progress':'142 of 144 left','nearestTree':'B01-P0017, 8 m'},
 {'hasWork':True,'fix':True,'arrived':True,'plants':True,'chosen':True,'tree':'B01-P0101','treeDistance':12,'treeDirection':'south-west'},
 {'hasWork':True,'fix':True,'arrived':True,'plants':True,'chosen':True,'tree':'B01-P0101','treeNear':True},
 {'hasWork':True,'fix':True,'arrived':True,'formOpen':True,'tree':'B01-P0101'},
 {'hasWork':True,'fix':True,'arrived':True,'recorded':True,'tree':'B01-P0101','sent':False,'offline':False,'nextTree':'B01-P0102'},
 {'hasWork':True,'fix':True,'arrived':True,'plants':False,'division':'Cluster 2'},
 {'hasWork':True,'left':True,'distance':180,'direction':'south','division':'Cluster 2'},
 {'hasWork':True,'gpsLost':True,'wasReady':True},
 {'hasWork':True,'finish':True,'remaining':12,'division':'Cluster 2'}
]
field_logic = rootdir / 'field_logic.js'
guide_script = "const fs=require('fs'),vm=require('vm'),input=JSON.parse(process.argv[2]);let s=fs.readFileSync(process.argv[1],'utf8').replace(/^\\.pragma library\\s*/m,'');let c={input};vm.runInNewContext(s+';this.out=input.map(x=>guideState(x))',c);process.stdout.write(JSON.stringify(c.out));"
flow_guides = json.loads(subprocess.check_output(['node','-e',guide_script,str(field_logic),json.dumps(flow_inputs)],text=True))
def flow_map_settings(state):
    ms=MapSettings()
    if state == 8: ms._map_units_per_pixel=0.000003
    worker=walk_start if state in (6,14) else [walk_data['tree']['lat']+0.000025,walk_data['tree']['lon']] if state==9 else [walk_data['tree']['lat'],walk_data['tree']['lon']]
    target=[walk_data['tree']['lat'],walk_data['tree']['lon']]
    ms.center_lat=(worker[0]+target[0])/2-0.0012; ms.center_lon=(worker[1]+target[1])/2
    return ms
for index, guide in enumerate(flow_guides, 1):
    state = guide['state']
    cases[f'flow_{index:02d}'] = ('DivisionMapScreen.qml', {'selected':feature if state >= 6 else None,'divisions':[feature] if state >= 6 else [], 'guide':guide,'guidanceDistance':str(guide.get('line','')).split('\n')[0],
      'ready':bool(guide['state'] in (8,9,10,11,12,13)), 'positionSource':position_source,'plants':plants,
      'mapSettings':flow_map_settings(state),'mapPlants':[dict(p, radius_m=p['r']) for p in walk_trees] if state >= 8 else [],
      'chosenPlant':({'id':walk_data['tree']['id'],'lat':walk_data['tree']['lat'],'lon':walk_data['tree']['lon'],'radius_m':3.4,'distance_m':0,'done':False} if guide['state'] in (9,10,11,12) else None),
      'formLayers':[{'id':'disease_verification','name':'Disease verification'},{'id':'pest_scouting','name':'Pest scouting'},{'id':'plant_health','name':'Plant health'}],
      'positionRows':[],'currentFix':(None if state in (1,2,3,4,5,15,16) else {'lat':walk_start[0],'lon':walk_start[1]} if state in (6,14) else {'lat':walk_data['tree']['lat']+0.000025,'lon':walk_data['tree']['lon']} if state==9 else {'lat':walk_data['tree']['lat'],'lon':walk_data['tree']['lon']}),'doneCount':1,'totalCount':144,'nearbyCount':144})
sizes=[(412,892),(360,740)]
dpr = app.primaryScreen().devicePixelRatio()
engine.rootContext().setContextProperty('agritwinBuild', True)
warnings=[]; engine.warnings.connect(lambda ws:warnings.extend(w.toString() for w in ws))
failures=[]; hashes={}; rendered=[]
def render(name,qml,props,w,h):
    win=QQuickWindow(); win.resize(w,h); win.setColor('#202528')
    if name.startswith('flow_'):
        win.setColor('#dce8dc')
        if props.get('mapSettings'):
            props['mapSettings'].width=w; props['mapSettings'].height=h
        engine.rootContext().setContextProperty('CoordinateReferenceSystemUtils',crs_utils)
    comp=QQmlComponent(engine,QUrl.fromLocalFile(str(rootdir/qml)))
    if comp.isError(): raise RuntimeError('\n'.join(e.toString() for e in comp.errors()))
    initial={'graphite':graphite,'visible':True,'width':w,'height':h,'safeTop':36,'safeBottom':24,**props}
    initial.pop('scrollToBottom',None)
    obj=comp.createWithInitialProperties(initial,engine.rootContext())
    if obj is None: raise RuntimeError(qml+': '+'; '.join(e.toString() for e in comp.errors()))
    if name == 'flow_11': obj.setVisible(False)
    if name == 'position_collapsed': obj.setProperty('positionCollapsed', True)
    obj.setParentItem(win.contentItem()); win.show()
    for _ in range(8): app.processEvents(); time.sleep(.025)
    if name == 'flow_08' and (w,h) == (412,892):
        clusters_value = obj.property('markerClusters')
        clusters = clusters_value.toVariant() if hasattr(clusters_value, 'toVariant') else clusters_value
        clusters = clusters or []
        sizes = [len(group.get('plants', [])) for group in clusters]
        if sum(sizes) != 144 or not any(size > 1 for size in sizes):
            failures.append(f"144-tree density clustering failed at 120x35m extent: {len(clusters)} groups, {sum(sizes)} markers")
        else:
            print(f"120x35m tree density: 144 markers in {len(sizes)} clusters; largest {max(sizes)}")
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
        elif not finish.isVisible():
            failures.append(path.name + ': secondary action is not visible')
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
