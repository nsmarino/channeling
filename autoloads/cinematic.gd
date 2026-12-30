extends CanvasLayer

## Global cinematic overlay + control-handoff broker. Autoloaded so it sits above
## every scene (HUD included) and is reachable from anywhere as `Cinematic`.
##
## Owns two things:
##   - the letterbox: two black bars that slide in from the top and bottom, and
##   - the cutscene bracket: `begin()` emits Events.cutscene_started (the player
##     freezes itself and hands over its camera) and `end()`, once the bars have
##     retracted, emits Events.cutscene_finished (control returns).
##
## Cutscenes are Interactions now (`start_on_enter` + a TimelineStep, see
## objects/cutscene/ExampleCutscene.tscn); they freeze the player themselves and
## only borrow the bars here, via `show_bars()` / `hide_bars()`. `begin()` / `end()`
## remain for code that wants the bars AND the cutscene freeze in one call.
##
## Also owns a full-screen black overlay for fade transitions — `fade_out()` to
## black, `fade_in()` back — drawn above the bars so it covers everything.
##
## And it hides the HUD: `hide_hud(self)` / `show_hud(self)`. Every CanvasLayer in
## the `hud_layer` group fades together; dialogue and prompts aren't in it, so they
## still show. The HUD stays hidden while ANYONE wants it hidden, and a claim ends by
## itself when its owner leaves the tree, so a cut-short cutscene can't lose the HUD.

## Height of each bar (px) at full letterbox.
@export var bar_height: float = 90.0
## How long the bars take to slide in / out (seconds).
@export var slide_duration: float = 0.4
## Default length of a fade to / from black (seconds).
@export var fade_duration: float = 0.35
## Default length of the HUD fading out / in (seconds).
@export var hud_fade_duration: float = 0.25

var _top: ColorRect = null
var _bottom: ColorRect = null
var _tween: Tween = null
var _fade: ColorRect = null
var _fade_tween: Tween = null
# Nodes currently wanting the HUD hidden.
var _hud_hiders: Array[Node] = []
var _hud_alpha: float = 1.0
var _hud_tween: Tween = null


func _ready() -> void:
	# Above the HUD (a plain CanvasLayer sits at layer 1).
	layer = 128
	_top = _make_bar(true)
	_bottom = _make_bar(false)
	_fade = _make_fade()  # added last, so it draws over the bars


## Start a cutscene: raise the letterbox and tell the world (the player suspends
## itself). Pass -1 to fall back to the exported defaults.
func begin(height: float = -1.0, duration: float = -1.0) -> void:
	Events.cutscene_started.emit()
	show_bars(height, duration)


## End a cutscene: drop the letterbox, and once it's gone return control.
func end(duration: float = -1.0) -> void:
	var tw := hide_bars(duration)
	tw.finished.connect(func() -> void: Events.cutscene_finished.emit(), CONNECT_ONE_SHOT)


## Slide the bars in without touching player control. Await the returned tween
## to wait for them. -1 = the exported defaults.
func show_bars(height: float = -1.0, duration: float = -1.0) -> Tween:
	var h: float = bar_height if height < 0.0 else height
	var d: float = slide_duration if duration < 0.0 else duration
	return _slide(h, -h, d)


## Slide the bars out without touching player control.
func hide_bars(duration: float = -1.0) -> Tween:
	var d: float = slide_duration if duration < 0.0 else duration
	return _slide(0.0, 0.0, d)


## Fade the screen to black. Await the returned tween to wait for it.
func fade_out(duration: float = -1.0) -> Tween:
	return _fade_to(1.0, fade_duration if duration < 0.0 else duration)


## Fade back in from black.
func fade_in(duration: float = -1.0) -> Tween:
	return _fade_to(0.0, fade_duration if duration < 0.0 else duration)


## Hide the HUD until `who` calls show_hud() or leaves the tree. 0 = at once,
## -1 = the default fade.
func hide_hud(who: Node, duration: float = -1.0) -> void:
	if who in _hud_hiders:
		return
	_hud_hiders.append(who)
	who.tree_exiting.connect(show_hud.bind(who), CONNECT_ONE_SHOT)
	_fade_hud(duration)


## Drop `who`'s claim. The HUD returns once nobody else is hiding it. Harmless if
## `who` wasn't.
func show_hud(who: Node, duration: float = -1.0) -> void:
	if who not in _hud_hiders:
		return
	_hud_hiders.erase(who)
	if who.tree_exiting.is_connected(show_hud):
		who.tree_exiting.disconnect(show_hud)
	_fade_hud(duration)


func is_hud_hidden() -> bool:
	return not _hud_hiders.is_empty()


func _fade_hud(duration: float) -> void:
	var target: float = 0.0 if is_hud_hidden() else 1.0
	var d: float = hud_fade_duration if duration < 0.0 else duration
	if _hud_tween != null and _hud_tween.is_valid():
		_hud_tween.kill()
	if d <= 0.0:
		_set_hud_alpha(target)
		return
	_hud_tween = create_tween()
	_hud_tween.tween_method(_set_hud_alpha, _hud_alpha, target, d)


# Tints each layer's whole canvas, so the HUD's own modulates and `visible` flags
# are left alone.
func _set_hud_alpha(alpha: float) -> void:
	_hud_alpha = alpha
	for node: Node in get_tree().get_nodes_in_group(&"hud_layer"):
		var hud := node as CanvasLayer
		if hud:
			hud.visible = alpha > 0.0
			RenderingServer.canvas_set_modulate(hud.get_canvas(), Color(1.0, 1.0, 1.0, alpha))


## Go black instantly, dropping any fade in progress.
func cut_to_black() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade.color.a = 1.0


## Drop any fade instantly — for cleanup when a sequence is cut short.
func clear_fade() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade.color.a = 0.0


func _fade_to(alpha: float, duration: float) -> Tween:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = create_tween().set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	_fade_tween.tween_property(_fade, ^"color:a", alpha, maxf(duration, 0.001))
	return _fade_tween


## A full-screen black rect, transparent until a fade raises it.
func _make_fade() -> ColorRect:
	var rect := ColorRect.new()
	rect.color = Color(0.0, 0.0, 0.0, 0.0)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(rect)
	return rect


## Move the bars to their targets, replacing any in-flight slide. `top_target` is
## the top bar's bottom edge; `bottom_target` is the bottom bar's top edge.
func _slide(top_target: float, bottom_target: float, duration: float) -> Tween:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween().set_parallel().set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	_tween.tween_property(_top, ^"offset_bottom", top_target, duration)
	_tween.tween_property(_bottom, ^"offset_top", bottom_target, duration)
	return _tween


## A full-width black bar anchored to the top (or bottom) edge, collapsed to zero
## height. Anchors keep it correct across viewport resizes.
func _make_bar(is_top: bool) -> ColorRect:
	var bar := ColorRect.new()
	bar.color = Color.BLACK
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.anchor_left = 0.0
	bar.anchor_right = 1.0
	if is_top:
		bar.anchor_top = 0.0
		bar.anchor_bottom = 0.0
	else:
		bar.anchor_top = 1.0
		bar.anchor_bottom = 1.0
	bar.offset_left = 0.0
	bar.offset_right = 0.0
	bar.offset_top = 0.0
	bar.offset_bottom = 0.0
	add_child(bar)
	return bar
