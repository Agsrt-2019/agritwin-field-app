pragma Singleton
import QtQuick
QtObject {
  property int nextLayer: 0
  function memoryLayerFromJsonString(){ nextLayer++; return ({ id: 'test-layer-' + nextLayer, readOnly: false, flags: 0 }) }
  function createFeatureIteratorFromExpression(){return null}
  function reprojectPoint(){return null}
  function point(){return null}
}
