class_name AndroidSecondDisplay
extends RefCounted

## Shows a texture on a second display (a TV) on Android, while the game keeps the phone's screen.
## Uses Android's Presentation API through JavaClassWrapper, so no plugin or Gradle build is needed.
##
## Everything runs on the game's thread, which owns the GL context, except _open_on_ui and _close_on_ui.
## Android only lets its UI thread touch windows. The two never use Java at the same time:
## is_busy is true from the moment UI work is posted until it is done, and nothing else runs meanwhile.
##
## Needs the GL Compatibility renderer. _create_egl_surface reads private fields of Godot's own
## GLSurfaceView (checked with 4.8), so test it again after an engine upgrade.

const PRESENTATION_CATEGORY := "android.hardware.display.category.PRESENTATION"
## the picture is always drawn this high and scaled to the display, so text keeps its size
const PICTURE_HEIGHT := 1080

const EGL_DRAW := 0x3059
const EGL_READ := 0x305A
## GL ES creates a framebuffer when an unused name is bound. Godot's own names come from glGenFramebuffers,
## which skips used ones, so a fixed high number can't clash
const FBO := 0x7EC7
const GL_FRAMEBUFFER := 0x8D40
const GL_READ_FRAMEBUFFER := 0x8CA8
const GL_DRAW_FRAMEBUFFER := 0x8CA9
const GL_COLOR_ATTACHMENT0 := 0x8CE0
const GL_TEXTURE_2D := 0x0DE1
const GL_SCISSOR_TEST := 0x0C11
const GL_COLOR_BUFFER_BIT := 0x4000
const GL_LINEAR := 0x2601
## not focusable, so keys and the back gesture still go to the phone, and keep the screen on
const WINDOW_FLAGS := 0x8 | 0x80

var is_open := false
var is_busy := false
## what went wrong the last time it tried to open, empty if nothing did
var error := ""
## size of the picture to draw for this display
var size := Vector2i(1920, 1080)

var _activity: JavaObject
var _display: JavaObject
var _presentation: JavaObject
var _view: JavaObject
var _surface_texture: JavaObject
var _surface: JavaObject
var _view_size := Vector2i.ZERO
var _egl: JavaClass
var _gl20: JavaClass
var _gl30: JavaClass
var _egl_display: JavaObject
var _egl_context: JavaObject
var _egl_surface: JavaObject


static func is_supported() -> bool:
	return OS.get_name() == "Android" and Engine.has_singleton("AndroidRuntime") \
		and RenderingServer.get_current_rendering_method() == "gl_compatibility"


func _init() -> void:
	_activity = Engine.get_singleton("AndroidRuntime").getActivity()


## Returns the connected display an app can draw its own picture on, or null.
## Some casts are not marked as made for presentations, so any other display is tried too
func find_display() -> JavaObject:
	var displays: Array = _get_display_manager().getDisplays(PRESENTATION_CATEGORY)
	if displays:
		return displays[0]
	for display: JavaObject in _get_display_manager().getDisplays():
		if display.getDisplayId() != 0:
			return display
	return null


## Describes every display Android tells the game about, to find out what a cast really does
func describe_displays() -> String:
	var lines: Array[String] = []
	for d: JavaObject in _get_display_manager().getDisplays():
		lines.append("%d '%s' %dx%d flags=%d state=%d" % [
			d.getDisplayId(), d.getName(), d.getWidth(), d.getHeight(), d.getFlags(), d.getState()])
	return ", ".join(lines)


## Starts to open the window on the display. is_busy turns false when done, then call finish_open
func open(display: JavaObject) -> void:
	error = ""
	is_busy = true
	_display = display
	_view_size = Vector2i(maxi(display.getWidth(), 1), maxi(display.getHeight(), 1))
	size = Vector2i(roundi(float(_view_size.x) * PICTURE_HEIGHT / _view_size.y), PICTURE_HEIGHT)
	_surface_texture = JavaClassWrapper.wrap("android.graphics.SurfaceTexture").SurfaceTexture(false)
	_surface_texture.setDefaultBufferSize(_view_size.x, _view_size.y)
	_surface = JavaClassWrapper.wrap("android.view.Surface").Surface(_surface_texture)
	_run_on_ui(_open_on_ui)


## Prepares drawing once the window is open. Returns false and sets error if it can't
func finish_open() -> bool:
	if error.is_empty():
		error = _create_egl_surface()
	is_open = error.is_empty()
	if not is_open:
		close()
	return is_open


## Closes the window. is_busy turns false when done
func close() -> void:
	is_open = false
	if _egl_surface:
		_egl.eglDestroySurface(_egl_display, _egl_surface)
		_egl_surface = null
		_gl20.glDeleteFramebuffers(1, JavaClassWrapper.wrap("java.nio.IntBuffer").wrap(PackedInt32Array([FBO])))
	is_busy = true
	_run_on_ui(_close_on_ui)


## False once the display is disconnected, Android closes the window by itself then
func is_showing() -> bool:
	if not _presentation or not _presentation.isShowing():
		return false
	var w: int = _view.getWidth()
	var h: int = _view.getHeight()
	if w > 0 and h > 0:
		_view_size = Vector2i(w, h)
	return true


## Copies a GL texture to the display, stretched to fill it. Call it before the game draws its own frame.
## Returns false if the display is gone
func present(texture_id: int, texture_size: Vector2i) -> bool:
	var main_draw: JavaObject = _egl.eglGetCurrentSurface(EGL_DRAW)
	var main_read: JavaObject = _egl.eglGetCurrentSurface(EGL_READ)
	if not _egl.eglMakeCurrent(_egl_display, _egl_surface, _egl_surface, _egl_context):
		_egl.eglMakeCurrent(_egl_display, main_draw, main_read, _egl_context)
		return false
	_gl20.glDisable(GL_SCISSOR_TEST)
	_gl20.glBindFramebuffer(GL_READ_FRAMEBUFFER, FBO)
	_gl20.glFramebufferTexture2D(GL_READ_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, texture_id, 0)
	_gl20.glBindFramebuffer(GL_DRAW_FRAMEBUFFER, 0)
	# Godot keeps viewport textures upside down for GL, so flip it back
	_gl30.glBlitFramebuffer(0, 0, texture_size.x, texture_size.y, 0, _view_size.y, _view_size.x, 0,
		GL_COLOR_BUFFER_BIT, GL_LINEAR)
	_gl20.glBindFramebuffer(GL_FRAMEBUFFER, 0)
	var swapped: bool = _egl.eglSwapBuffers(_egl_display, _egl_surface)
	_egl.eglMakeCurrent(_egl_display, main_draw, main_read, _egl_context)
	return swapped


func _get_display_manager() -> JavaObject:
	return _activity.getSystemService("display")


func _run_on_ui(callable: Callable) -> void:
	var runtime: Object = Engine.get_singleton("AndroidRuntime")
	_activity.runOnUiThread(runtime.createRunnableFromGodotCallable(callable))


func _open_on_ui() -> void:
	_presentation = JavaClassWrapper.wrap("android.app.Presentation").Presentation(_activity, _display)
	if not _presentation:
		error = "NO WINDOW: %s" % _pop_exception()
		is_busy = false
		return
	_view = JavaClassWrapper.wrap("android.view.TextureView").TextureView(_presentation.getContext())
	_view.setSurfaceTexture(_surface_texture)
	_presentation.getWindow().addFlags(WINDOW_FLAGS)
	_presentation.setContentView(_view)
	_presentation.show()
	var problem := _pop_exception()
	if problem:
		error = "NO WINDOW: %s" % problem
	is_busy = false


func _close_on_ui() -> void:
	if _presentation:
		_presentation.dismiss()
	if _surface:
		_surface.release()
	_presentation = null
	_view = null
	_surface = null
	_surface_texture = null
	_display = null
	is_busy = false


## Makes the TV window a second target for the game's own GL context, so textures need no copy through
## the CPU. The surface needs the same EGLConfig as the context. Android only returns configs in arrays,
## which JavaClassWrapper can't pass around, so take it from Godot's GLSurfaceView instead.
func _create_egl_surface() -> String:
	_egl = JavaClassWrapper.wrap("android.opengl.EGL14")
	_gl20 = JavaClassWrapper.wrap("android.opengl.GLES20")
	_gl30 = JavaClassWrapper.wrap("android.opengl.GLES30")
	_egl_display = _egl.eglGetCurrentDisplay()
	_egl_context = _egl.eglGetCurrentContext()

	var gl_view := _find_gl_view(_activity.getWindow().getDecorView())
	if not gl_view:
		return "NO GL VIEW"
	var gl_package := "org.godotengine.godot.gl.GLSurfaceView"
	var gl_thread := _read_field(gl_view, gl_package, "mGLThread")
	var factory := _read_field(gl_view, gl_package, "mEGLWindowSurfaceFactory")
	var helper := _read_field(gl_thread, gl_package + "$GLThread", "mEglHelper")
	var egl10 := _read_field(helper, gl_package + "$EglHelper", "mEgl")
	var display10 := _read_field(helper, gl_package + "$EglHelper", "mEglDisplay")
	var config10 := _read_field(helper, gl_package + "$EglHelper", "mEglConfig")
	var context10 := _read_field(helper, gl_package + "$EglHelper", "mEglContext")
	if not (factory and egl10 and display10 and config10 and context10):
		return "NO EGL CONFIG"
	var surface10: JavaObject = factory.createWindowSurface(egl10, display10, config10, _surface)
	if not surface10:
		return "NO EGL SURFACE"

	# Making it current once is the only way to get it as an EGL14 object, which is simpler to use
	var main_draw: JavaObject = _egl.eglGetCurrentSurface(EGL_DRAW)
	var main_read: JavaObject = _egl.eglGetCurrentSurface(EGL_READ)
	var egl_package := "javax.microedition.khronos.egl."
	var surface_class := _find_class(egl_package + "EGLSurface")
	var make_current: JavaObject = _find_class(egl_package + "EGL10").getMethod("eglMakeCurrent", [
		_find_class(egl_package + "EGLDisplay"), surface_class, surface_class,
		_find_class(egl_package + "EGLContext")])
	make_current.invoke(egl10, [display10, surface10, surface10, context10])
	_egl_surface = _egl.eglGetCurrentSurface(EGL_DRAW)
	if not _egl_surface or _egl_surface.equals(main_draw):
		_egl_surface = null
		return "EGL SURFACE REFUSED"
	# Never wait for the TV: with interval 0 a slow display drops frames instead of slowing the phone
	_egl.eglSwapInterval(_egl_display, 0)
	_egl.eglMakeCurrent(_egl_display, main_draw, main_read, _egl_context)
	return ""


func _find_gl_view(view: JavaObject) -> JavaObject:
	if view.get_java_class().get_java_class_name() == "org.godotengine.godot.GodotGLRenderView":
		return view
	if _find_class("android.view.ViewGroup").isInstance(view):
		for i in int(view.getChildCount()):
			var found := _find_gl_view(view.getChildAt(i))
			if found:
				return found
	return null


func _find_class(java_name: String) -> JavaObject:
	return JavaClassWrapper.wrap("java.lang.Class").forName(java_name)


## Reads a private field. Field.get is called by reflection because its name is taken by Object.get
func _read_field(object: JavaObject, java_class: String, field_name: String) -> JavaObject:
	if not object:
		return null
	var field: JavaObject = _find_class(java_class).getDeclaredField(field_name)
	if not field:
		return null
	field.setAccessible(true)
	var getter: JavaObject = _find_class("java.lang.reflect.Field").getMethod("get", [_find_class("java.lang.Object")])
	return getter.invoke(field, [object])


func _pop_exception() -> String:
	var exception: JavaObject = JavaClassWrapper.get_exception()
	return str(exception.toString()) if exception else ""
