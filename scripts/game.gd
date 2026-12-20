extends Control
## Space Explorer 2D — mobile-first rocket construction and orbital flight prototype.
## All craft and celestial body visuals are drawn procedurally; no external assets required.

const PARTS := {
    "Command Pod": {"label":"Капсула", "mass":1.8, "cost":120, "color":Color("#dce8f4"), "height":48, "width":42, "kind":"pod"},
    "Nose Cone": {"label":"Обтекатель", "mass":0.25, "cost":35, "color":Color("#e9edf5"), "height":34, "width":42, "kind":"nose"},
    "Small Tank": {"label":"Малый бак", "mass":0.8, "fuel":18.0, "cost":55, "color":Color("#4e9bbd"), "height":54, "width":42, "kind":"tank"},
    "Large Tank": {"label":"Большой бак", "mass":1.6, "fuel":42.0, "cost":95, "color":Color("#367da9"), "height":82, "width":48, "kind":"tank"},
    "Engine": {"label":"Двигатель", "mass":1.1, "thrust":145.0, "isp":245.0, "cost":110, "color":Color("#b9c5d2"), "height":38, "width":48, "kind":"engine"},
    "Decoupler": {"label":"Разделитель", "mass":0.25, "cost":30, "color":Color("#e4a64d"), "height":12, "width":48, "kind":"decoupler"},
    "Booster": {"label":"Ускоритель", "mass":1.0, "fuel":22.0, "thrust":95.0, "isp":220.0, "cost":90, "color":Color("#d66e4d"), "height":72, "width":24, "kind":"booster"},
    "Landing Legs": {"label":"Опоры", "mass":0.45, "cost":40, "color":Color("#aab7c6"), "height":30, "width":58, "kind":"legs"},
    "Solar Panel": {"label":"Солнечная панель", "mass":0.2, "cost":45, "color":Color("#4779b9"), "height":18, "width":66, "kind":"panel"}
}
const G := 6.67430e-11
const EARTH_MASS := 5.972e24
const EARTH_RADIUS := 6371000.0
const MOON_MASS := 7.342e22
const MOON_RADIUS := 1737400.0
const MU := G * EARTH_MASS
const SCALE := 1.0 / 90000.0
const FIXED_DT := 1.0 / 60.0

enum Screen { MENU, EDITOR, FLIGHT }
var screen: Screen = Screen.MENU
var stack: Array[String] = ["Engine", "Large Tank", "Small Tank", "Command Pod"]
var selected_part := "Large Tank"
var flight_active := false
var sim_time := 0.0
var sim_speed := 1.0
var ship_pos := Vector2(0, -EARTH_RADIUS - 120000.0)
var ship_vel := Vector2(0, 0)
var ship_angle := 0.0
var throttle := 0.0
var fuel := 0.0
var max_fuel := 0.0
var stage_index := 0
var detached_stages: Array = []
var orbit_camera := Vector2.ZERO
var touch_turn := 0.0
var paused := false
var ui: Control
var canvas: Control
var hud_label: Label
var message_label: Label
var last_frame := 0.0
var accumulator := 0.0
var save_path := "user://craft_save.json"

func _ready() -> void:
    get_viewport().size_changed.connect(queue_redraw)
    _build_ui()
    _show_screen(Screen.MENU)
    _load_craft()

func _build_ui() -> void:
    ui = Control.new()
    ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    add_child(ui)
    canvas = Control.new()
    canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    canvas.draw.connect(_draw_world)
    ui.add_child(canvas)
    _rebuild_ui()

func _clear_ui() -> void:
    for child in ui.get_children():
        if child != canvas:
            child.queue_free()

func _rebuild_ui() -> void:
    _clear_ui()
    var root := VBoxContainer.new()
    root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    root.add_theme_constant_override("separation", 10)
    root.add_theme_constant_override("margin_left", 22)
    root.add_theme_constant_override("margin_right", 22)
    root.add_theme_constant_override("margin_top", 22)
    root.add_theme_constant_override("margin_bottom", 22)
    ui.add_child(root)
    if screen == Screen.MENU:
        root.add_child(_spacer(2))
        root.add_child(_label("SPACE EXPLORER", 34, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER))
        root.add_child(_label("КОСМИЧЕСКАЯ ПРОГРАММА", 15, Color("#91b8e9"), HORIZONTAL_ALIGNMENT_CENTER))
        root.add_child(_spacer(2))
        root.add_child(_button("НОВАЯ МИССИЯ  •  РЕДАКТОР", func(): _show_screen(Screen.EDITOR)))
        root.add_child(_button("ПРОДОЛЖИТЬ ПОЛЁТ", func(): _show_screen(Screen.FLIGHT)))
        root.add_child(_button("УПРАВЛЕНИЕ И ФИЗИКА", _show_help))
        root.add_child(_spacer(3))
        root.add_child(_label("Собери ракету из деталей, выйди на орбиту и попробуй добраться до Луны.", 15, Color("#b5c5df"), HORIZONTAL_ALIGNMENT_CENTER))
    elif screen == Screen.EDITOR:
        root.add_child(_header("СБОРЩИК РАКЕТ", "← МЕНЮ", func(): _show_screen(Screen.MENU)))
        var info := _label("Добавляй детали снизу вверх. Выбранная деталь добавится сверху конструкции.", 13, Color("#aebfda"))
        root.add_child(info)
        var preview := Control.new()
        preview.custom_minimum_size = Vector2(0, 350)
        preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
        preview.draw.connect(_draw_rocket_preview.bind(preview))
        root.add_child(preview)
        var summary := _label("Масса: %.1f т   •   Топливо: %.0f ед." % [_craft_mass(), _craft_fuel()], 14, Color("#d8e8ff"))
        root.add_child(summary)
        var grid := GridContainer.new()
        grid.columns = 3
        grid.add_theme_constant_override("h_separation", 6)
        grid.add_theme_constant_override("v_separation", 6)
        for key in PARTS.keys():
            var p: Dictionary = PARTS[key]
            var b := _button(p.label + "\n" + str(p.cost) + " cr", func(): _add_part(key))
            b.custom_minimum_size = Vector2(0, 57)
            grid.add_child(b)
        root.add_child(grid)
        var actions := HBoxContainer.new()
        actions.add_child(_button("↶ УБРАТЬ", _remove_part))
        actions.add_child(_button("СОХРАНИТЬ", _save_craft))
        actions.add_child(_button("ЗАПУСК 🚀", _launch))
        root.add_child(actions)
    elif screen == Screen.FLIGHT:
        root.add_child(_header("ЦЕНТР УПРАВЛЕНИЯ", "АНГАР", func(): _show_screen(Screen.EDITOR)))
        hud_label = _label("", 15, Color.WHITE)
        root.add_child(hud_label)
        root.add_child(_spacer(1))
        root.add_child(_label("ТЯГА ДВИГАТЕЛЯ", 13, Color("#a9c5e8")))
        var slider := HSlider.new()
        slider.min_value = 0
        slider.max_value = 100
        slider.value = throttle
        slider.value_changed.connect(func(v): throttle = v / 100.0)
        slider.custom_minimum_size.y = 42
        root.add_child(slider)
        var row := HBoxContainer.new()
        row.add_child(_button("⟲ ПОВОРОТ", func(): touch_turn = -1.0))
        row.add_child(_button("СТОП ПОВОРОТА", func(): touch_turn = 0.0))
        row.add_child(_button("ПОВОРОТ ⟳", func(): touch_turn = 1.0))
        root.add_child(row)
        var row2 := HBoxContainer.new()
        row2.add_child(_button("РАЗДЕЛИТЬ СТУПЕНЬ", _stage))
        row2.add_child(_button("ПАУЗА / ПУСК", func(): paused = not paused))
        row2.add_child(_button("×1 / ×5", func(): sim_speed = 5.0 if sim_speed == 1.0 else 1.0))
        root.add_child(row2)
        message_label = _label("Управляй тягой и углом. Для устойчивой орбиты нужна горизонтальная скорость.", 13, Color("#aebfda"))
        root.add_child(message_label)
        root.add_child(_spacer(1))

func _show_screen(s: Screen) -> void:
    screen = s
    if screen == Screen.FLIGHT and ship_pos.length() < 1.0:
        _launch()
        return
    _rebuild_ui()
    canvas.queue_redraw()

func _header(title: String, action: String, callback: Callable) -> Control:
    var row := HBoxContainer.new()
    var l := _label(title, 20, Color.WHITE)
    l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    row.add_child(l)
    row.add_child(_button(action, callback))
    return row

func _label(text: String, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
    var l := Label.new()
    l.text = text
    l.add_theme_font_size_override("font_size", size)
    l.add_theme_color_override("font_color", color)
    l.horizontal_alignment = align
    l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    return l

func _button(text: String, callback: Callable) -> Button:
    var b := Button.new()
    b.text = text
    b.custom_minimum_size = Vector2(0, 48)
    b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    b.add_theme_font_size_override("font_size", 14)
    b.pressed.connect(callback)
    return b

func _spacer(weight: float) -> Control:
    var c := Control.new()
    c.size_flags_vertical = Control.SIZE_EXPAND_FILL
    c.size_flags_stretch_ratio = weight
    return c

func _add_part(key: String) -> void:
    if stack.size() >= 14:
        return
    stack.append(key)
    _rebuild_ui()
    canvas.queue_redraw()

func _remove_part() -> void:
    if not stack.is_empty():
        stack.pop_back()
    _rebuild_ui()
    canvas.queue_redraw()

func _craft_mass() -> float:
    var m := 0.0
    for p in stack:
        m += float(PARTS[p].mass)
        if PARTS[p].has("fuel"):
            m += float(PARTS[p].fuel) * 0.012
    return m

func _craft_fuel() -> float:
    var f := 0.0
    for p in stack:
        f += float(PARTS[p].get("fuel", 0.0))
    return f

func _save_craft() -> void:
    var file := FileAccess.open(save_path, FileAccess.WRITE)
    if file:
        file.store_string(JSON.stringify({"parts": stack}))
        message_label = null
    _rebuild_ui()

func _load_craft() -> void:
    if not FileAccess.file_exists(save_path):
        return
    var data = JSON.parse_string(FileAccess.get_file_as_string(save_path))
    if data is Dictionary and data.has("parts"):
        var loaded: Array = data.parts
        if loaded.size() <= 14:
            stack.clear()
            for item in loaded:
                if PARTS.has(str(item)):
                    stack.append(str(item))

func _launch() -> void:
    if not stack.has("Engine") or _craft_fuel() <= 0.0:
        if screen == Screen.EDITOR:
            _rebuild_ui()
        return
    fuel = _craft_fuel()
    max_fuel = fuel
    ship_pos = Vector2(0, -(EARTH_RADIUS + 120000.0))
    ship_vel = Vector2(0, 0)
    ship_angle = 0.0
    throttle = 0.0
    sim_time = 0.0
    stage_index = 0
    detached_stages.clear()
    paused = false
    _show_screen(Screen.FLIGHT)

func _stage() -> void:
    if stage_index < 4:
        stage_index += 1
        if message_label:
            message_label.text = "Ступень %d отделена. Масса ракеты уменьшена." % stage_index

func _physics_process(delta: float) -> void:
    if screen != Screen.FLIGHT or paused:
        return
    accumulator += min(delta, 0.1) * sim_speed
    while accumulator >= FIXED_DT:
        _simulate(FIXED_DT)
        accumulator -= FIXED_DT
    canvas.queue_redraw()

func _simulate(dt: float) -> void:
    sim_time += dt
    var r := max(ship_pos.length(), EARTH_RADIUS)
    var grav := -MU * ship_pos / pow(r, 3)
    var moon_vec := Vector2(384400000.0, 0.0)
    var rel := ship_pos - moon_vec
    var mr := max(rel.length(), MOON_RADIUS)
    grav += -G * MOON_MASS * rel / pow(mr, 3)
    var engine_thrust := 0.0
    if throttle > 0.0 and fuel > 0.0:
        var engines := 0
        for p in stack:
            if p == "Engine": engines += 1
        engine_thrust = 145000.0 * engines * throttle
        var burn := engine_thrust / (245.0 * 9.80665) * dt
        var used := min(fuel, burn)
        fuel -= used
        var mass := max(_craft_mass() + fuel * 0.012, 0.5)
        var direction := Vector2(sin(ship_angle), -cos(ship_angle))
        grav += direction * (engine_thrust / (mass * 1000.0))
    ship_vel += grav * dt
    ship_pos += ship_vel * dt
    ship_angle += touch_turn * dt * 0.9
    if ship_pos.length() < EARTH_RADIUS + 1800.0:
        ship_pos = ship_pos.normalized() * (EARTH_RADIUS + 1800.0)
        ship_vel = Vector2.ZERO
        throttle = 0.0
        if message_label: message_label.text = "Касание поверхности. Проверь скорость посадки и тягу."
    if ship_pos.length() > 1.2e9:
        ship_pos = ship_pos.normalized() * 1.2e9
    if hud_label:
        var altitude := (ship_pos.length() - EARTH_RADIUS) / 1000.0
        hud_label.text = "ВЫСОТА  %.1f км     СКОРОСТЬ  %.0f м/с\nТОПЛИВО  %.1f / %.1f     УГОЛ  %.0f°\nВРЕМЯ МИССИИ  %.0f с" % [altitude, ship_vel.length(), fuel, max_fuel, rad_to_deg(ship_angle), sim_time]

func _draw_world() -> void:
    var size := get_viewport_rect().size
    if screen == Screen.MENU:
        _draw_stars(canvas, size)
        _draw_planet(canvas, Vector2(size.x*0.5, size.y*0.65), min(size.x,size.y)*0.27, Color("#2677c4"), true)
        _draw_moon(canvas, Vector2(size.x*0.82,size.y*0.28), min(size.x,size.y)*0.065)
        _draw_ship(canvas, Vector2(size.x*0.5,size.y*0.4), 1.2, 0.0)
    elif screen == Screen.FLIGHT:
        _draw_stars(canvas, size)
        var center := Vector2(size.x*0.5,size.y*0.53)
        var alt := max(0.0, ship_pos.length()-EARTH_RADIUS)
        var earth_r := clamp(15000000.0 / (alt + 30000000.0), 22.0, 175.0)
        _draw_planet(canvas, center + Vector2(0,earth_r+65), earth_r, Color("#2476bd"), true)
        _draw_moon(canvas, center+Vector2(145,-190), 27)
        _draw_ship(canvas, center, 0.8, ship_angle)
        var radial := ship_pos.normalized()
        var tangent := Vector2(-radial.y, radial.x)
        var orbit_color := Color("#6a9bcf",0.7)
        canvas.draw_line(center, center + Vector2(ship_vel.dot(tangent), -ship_vel.dot(radial))*0.035, orbit_color, 2.0)
    else:
        _draw_stars(canvas, size)

func _draw_stars(target: Control, size: Vector2) -> void:
    for i in range(100):
        var x := fposmod(float(i*173+31), max(size.x,1.0))
        var y := fposmod(float(i*293+17), max(size.y,1.0))
        target.draw_circle(Vector2(x,y), 1.0 if i%5 else 1.7, Color(0.72,0.82,1.0,0.75))

func _draw_planet(target: Control, pos: Vector2, radius: float, base: Color, clouds: bool) -> void:
    target.draw_circle(pos, radius*1.08, Color("#4aa9e8",0.24))
    target.draw_circle(pos, radius, base)
    target.draw_colored_polygon(PackedVector2Array([pos+Vector2(-radius*.85,-radius*.1),pos+Vector2(-radius*.3,-radius*.55),pos+Vector2(radius*.1,-radius*.4),pos+Vector2(radius*.45,-radius*.7),pos+Vector2(radius*.8,-radius*.2),pos+Vector2(radius*.5,radius*.25),pos+Vector2(-radius*.1,radius*.18)]),Color("#398c62"))
    target.draw_arc(pos, radius, PI, TAU, 48, Color("#78c8ff",0.65), 2.0)
    if clouds:
        target.draw_arc(pos+Vector2(-radius*.1,-radius*.1),radius*.72,PI*1.1,PI*1.85,24,Color("#dceeff",0.24),max(2.0,radius*.025))

func _draw_moon(target: Control, pos: Vector2, radius: float) -> void:
    target.draw_circle(pos,radius,Color("#aeb9ca"))
    target.draw_circle(pos+Vector2(-radius*.25,-radius*.2),radius*.18,Color("#8794a8"))
    target.draw_circle(pos+Vector2(radius*.3,radius*.22),radius*.12,Color("#8794a8"))
    target.draw_circle(pos+Vector2(radius*.2,-radius*.4),radius*.08,Color("#8794a8"))

func _draw_ship(target: Control, pos: Vector2, scale: float, angle: float) -> void:
    var transform := Transform2D(angle,pos)
    var body := PackedVector2Array([Vector2(0,-38),Vector2(13,-12),Vector2(11,28),Vector2(-11,28),Vector2(-13,-12)])
    var pts := PackedVector2Array()
    for p in body: pts.append(transform * (p*scale))
    target.draw_colored_polygon(pts,Color("#d8e3ee"))
    target.draw_circle(transform*Vector2(0,-10)*scale,5*scale,Color("#56a8dc"))
    target.draw_colored_polygon(PackedVector2Array([transform*Vector2(-9,20)*scale,transform*Vector2(0,45)*scale,transform*Vector2(9,20)*scale]),Color("#f39a45"))

func _draw_rocket_preview(target: Control, box: Control) -> void:
    var center := Vector2(box.size.x*0.5,box.size.y*0.88)
    var y := 0.0
    for key in stack:
        var p: Dictionary = PARTS[key]
        var h := float(p.height)
        var w := float(p.width)
        var rect := Rect2(center.x-w*0.5,center.y-y-h,w,h)
        var kind: String = p.kind
        if kind == "nose":
            target.draw_colored_polygon(PackedVector2Array([Vector2(center.x,rect.position.y-24),Vector2(rect.position.x,rect.position.y+5),Vector2(rect.end.x,rect.position.y+5)]),p.color)
            y += 24
        elif kind == "legs":
            target.draw_line(Vector2(rect.position.x+5,rect.position.y),Vector2(rect.position.x-12,rect.end.y+12),p.color,4)
            target.draw_line(Vector2(rect.end.x-5,rect.position.y),Vector2(rect.end.x+12,rect.end.y+12),p.color,4)
        elif kind == "panel":
            target.draw_rect(rect,p.color)
            target.draw_line(Vector2(rect.position.x,rect.position.y),Vector2(rect.end.x,rect.end.y),Color("#9bc9f4"),2)
        else:
            target.draw_rect(rect,p.color)
            target.draw_rect(rect,Color("#e4edf7"),false,2)
            if kind == "pod":
                target.draw_circle(rect.get_center()+Vector2(0,-4),8,Color("#4f9cc9"))
            if kind == "engine":
                target.draw_rect(Rect2(center.x-12,rect.end.y-5,24,10),Color("#68788a"))
        y += h

func _show_help() -> void:
    var d := AcceptDialog.new()
    d.dialog_text = "Сборка: добавляй бак, двигатель и капсулу в стек. Полёт: тяга расходует топливо, гравитация Земли и Луны рассчитывается по закону Ньютона. Управление поворотом меняет направление тяги. Для орбиты нужна горизонтальная скорость около 7,8 км/с на низкой орбите."
    add_child(d)
    d.popup_centered()
