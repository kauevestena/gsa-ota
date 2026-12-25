extends SceneTree
const C=preload("res://science/facade_capture.gd")
func _initialize()->void:
 var count:=0
 for center: Array in [[-3.0,12.0,2.0],[0.0,12.0,2.0],[3.0,12.0,2.0],[0.001,12.0,2.001],[1e12,12.0,2.0]]:
  for east: float in [-5.0,-2.0,-.00000001,0.0,2.0,5.0]:
   for forward: float in [-.01,.25,1.5,3.0,12.0]:
    for speed: Array in [[0.0,0.0,0.0],[3.0,0.0,0.0],[0.0,4.0,0.0],[20.0,0.0,1.0]]:
     var origin: Array=[center[0]+east,center[1]-forward,center[2]-.25]
     var result:=C.capture("test","facade-a",center,origin,speed,12.0)
     var known:=C._sample(center,origin,speed)
     if known.has("reason"):
      assert(result==known)
     else:
      assert(result.cells==C._visible_cells_original(center,origin,speed))
      assert(result.pixel==known.pixel and result.blur_px==known.blur_px)
     count+=1
 print("GSA_OTA_FACADE_CORNER_CACHE_EXACT_PASS ",count)
 quit()
