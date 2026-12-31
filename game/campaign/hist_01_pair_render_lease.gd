extends RefCounted
## A photo overlay owns a lease, not the viewport's shared 3D flag.

static var _viewports: Dictionary = {}
var _viewport_id := 0


func acquire(viewport: Viewport) -> void:
	var id := viewport.get_instance_id()
	if _viewport_id == id:
		return
	release()
	if not _viewports.has(id):
		_viewports[id] = {"ref": weakref(viewport), "prior": viewport.disable_3d, "owners": 0}
	_viewport_id = id
	_viewports[id].owners += 1
	viewport.disable_3d = true


func owns(viewport: Viewport) -> bool:
	return _viewport_id != 0 and _viewport_id == viewport.get_instance_id()


func release() -> void:
	if _viewport_id == 0:
		return
	var id := _viewport_id
	_viewport_id = 0
	var state: Dictionary = _viewports[id]
	state.owners -= 1
	if state.owners != 0:
		return
	var viewport: Viewport = state.ref.get_ref()
	if is_instance_valid(viewport):
		viewport.disable_3d = state.prior
	_viewports.erase(id)
