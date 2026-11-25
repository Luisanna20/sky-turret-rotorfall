extends RefCounted

const VOICE := preload("res://audio/fire_in_the_hole.wav")
const WARN := 2.65
const RUN := 3.25
const BLAST := 5.15
const RESULT := 9.35

var time := 0.0
var flank: int
var soldiers: Array
var origins := PackedVector2Array()
var joined_at := PackedFloat64Array()
var crew_count: int
var charge: Vector2

func _init(squad: Array, side: int, base: Vector2) -> void:
	soldiers = squad
	crew_count = squad.size()
	flank = side
	charge = base + Vector2(side * 76, 0)
	for actor in soldiers:
		origins.append(actor.pos)
		joined_at.append(0.0)
		actor.in_finale = true

func advance(game, delta: float) -> void:
	var before := time
	time += delta
	if time >= WARN:
		for actor in game.troopers:
			if actor.alive and actor.landed and not actor.get("in_finale", false):
				actor.in_finale = true
				soldiers.append(actor)
				origins.append(actor.pos)
				joined_at.append(time)
	if before < WARN and time >= WARN:
		game._play_sound(VOICE, -3)
	if before < BLAST and time >= BLAST:
		game.armor = 0
		game._explode(game.TURRET_CENTER, 145, 62, false)
		game._play_sound(game.HELICOPTER_FIRE, -1, 0.85)
		game._play_sound(game.METAL_CRASH, -3, 0.8)
	if before < RESULT and time >= RESULT:
		game._finish_defense(game.tr("tower_blast"))
	var zoom := 1.0 + 0.43*smoothstep(0.0,1.4,time)*(1.0-smoothstep(BLAST+0.35,RESULT-0.2,time))
	var shake := Vector2.ZERO
	if time >= BLAST:
		var kick := exp(-6.0*(time-BLAST))
		shake = Vector2(sin(time*96)*8,cos(time*84)*5)*kick
	game.scale = Vector2.ONE*zoom
	game.position = (1.0-zoom)*Vector2(charge.x,710) + shake

func actor_pos(i: int) -> Vector2:
	if i >= crew_count:
		var p := origins[i]
		# Anyone already down when the tower blows has time to run for cover.
		if joined_at[i] < BLAST:
			var begin := maxf(WARN + (i%4)*0.08, joined_at[i])
			var duration := clampf(BLAST-begin-0.32, 0.10, 1.35)
			var distance := (72.0 + (i%4)*9.0)*minf(duration/1.35,1.0)
			var end_x := clampf(p.x + soldiers[i].side*distance, 16, 1264)
			p.x = lerpf(p.x,end_x,smoothstep(begin,begin+duration,time))
		return p
	var line := charge + Vector2(flank*(8+17*i), -11)
	var p := origins[i].lerp(line, smoothstep(0.0,1.45,time))
	var escape := smoothstep(RUN+i*0.06,RUN+1.47+i*0.06,time)
	p.x += flank*(96+i*13)*escape
	return p

func draw_people(g) -> void:
	for i in range(soldiers.size()):
		if not soldiers[i].alive:
			continue
		var p := actor_pos(i)
		var crew := i < crew_count
		var delay := (i%4)*0.06
		var run_at := RUN+delay if crew else maxf(WARN+delay, joined_at[i])
		var retreat := time >= run_at
		var side: int = soldiers[i].side
		var facing := side if retreat else -side
		var prone_at := minf(run_at+1.65, BLAST)
		var dive := 0.0
		if joined_at[i] < BLAST:
			dive = smoothstep(maxf(run_at,prone_at-0.41),prone_at,time)
		var get_up := maxf(BLAST+0.55+(i%4)*0.12, joined_at[i])
		var rise := smoothstep(get_up,get_up+0.65,time)
		dive *= 1.0-rise
		var cheer := smoothstep(get_up+0.50,get_up+0.95,time)
		var beat := sin((time-get_up)*7.0+i)
		var crouch := smoothstep(1.18,1.55,time)*(1.0-smoothstep(WARN,RUN,time)) if crew else 0.0
		var walk := sin(time*(20 if retreat else 12)+i)*4.0
		if (time >= 1.45 and not retreat) or time >= BLAST:
			walk = 0.0
		var busy := sin(time*11+i)*1.6
		var hop := maxf(0,beat)*cheer*4.0 if i%2 == 0 else 0.0
		var pose := p + Vector2(0,6*crouch+8*dive-hop)
		g.draw_set_transform(pose, facing*dive*PI*0.5, Vector2(facing,1))
		for leg in [-1,1]:
			var foot := Vector2(leg*(2+walk)*(1.0-dive)-crouch*3, 11-6*crouch)
			g.draw_line(Vector2(leg*2,2),foot,Color("#626d51"),3.5)
			g.draw_line(foot,foot+Vector2(3,0),Color("#26312e"),2.8)
		g.draw_texture(g.JUMPER, Vector2(-10,-15))
		for arm: int in [-1,1]:
			var shoulder := Vector2(arm*4,-3)
			var hand := Vector2(arm*(7+crouch*3),1+crouch*(3+busy))
			var fist := Vector2(arm*(10+beat),-16+arm*beat*3)
			hand = hand.lerp(fist,cheer)
			var elbow := shoulder.lerp(hand,0.52)+Vector2(arm*2,1)
			g.draw_line(shoulder,elbow,Color("#718063"),3.5)
			g.draw_line(elbow,hand,Color("#bc9a77"),2.8)
			g.draw_circle(hand,1.6,Color("#d0ae8d"))
	g.draw_set_transform(Vector2.ZERO)

func draw_props(g) -> void:
	if time >= 1.72 and time < BLAST:
		g.draw_rect(Rect2(charge-Vector2(7,8), Vector2(14,8)),Color("#582b27"))
		for i in range(3):
			g.draw_rect(Rect2(charge+Vector2(-6+i*4,-7),Vector2(3,6)),Color("#c76745"))
	if time >= WARN and time < RUN+1.35:
		var speaker := actor_pos(1)+Vector2(0,-16)
		var warning: String = g.tr("blast_warning")
		var width: float = ceilf(g.font.get_string_size(warning, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x) + 20.0
		var box := Rect2(speaker-Vector2(width*0.5,42),Vector2(width,29))
		g.draw_rect(box,Color("#fff0c6"))
		g.draw_colored_polygon(PackedVector2Array([speaker-Vector2(9,14),speaker+Vector2(4,-14),speaker]),Color("#fff0c6"))
		g.draw_string(g.font,box.position+Vector2(0,20),warning,HORIZONTAL_ALIGNMENT_CENTER,box.size.x,15,Color("#2c2d25"))

func draw_wreck(g) -> void:
	var p: Vector2 = g.TURRET_CENTER
	g.draw_texture(g.CUPOLA, g.TURRET_PIVOT-Vector2(90,63),Color("#777268"))
	var silhouette := PackedVector2Array([Vector2(-55,15),Vector2(-46,-8),Vector2(-34,1),Vector2(-29,-22),Vector2(-19,0),Vector2(-7,-12),Vector2(1,4),Vector2(19,-7),Vector2(26,3),Vector2(43,-16),Vector2(48,9),Vector2(57,16)])
	g.draw_set_transform(p)
	g.draw_colored_polygon(silhouette,Color("#302e2a"))
	g.draw_line(Vector2(-24,7),Vector2(-69,-12),Color("#48473e"),5)
	g.draw_line(Vector2(16,7),Vector2(60,2),Color("#333b39"),5)
	for i in range(3):
		var glow := Vector2(-23+i*17,4+sin(time*7+i)*2)
		g.draw_circle(glow,3+sin(time*9+i),Color("#dc8147"))
	var age := time-BLAST
	if age < 1.15:
		for i in range(10):
			var v := Vector2(cos(i*2.4)*102, -80.0-(i%4)*37)
			var at := v*age + Vector2(0,146*age*age)
			var edge := Vector2.from_angle(i+age*(4+i%3))*float(4+i%5)
			if at.y < 16:
				g.draw_line(at-edge, at+edge, Color("#5d6057"), 3)
	for i in range(25):
		var t := fposmod(age-i*0.12,3.0)
		if age < i*0.12:
			continue
		var drift := Vector2(6*sin(i*2.3+t)+t*t*4+(i%3-1)*11,-t*40)
		g.draw_circle(drift,5+7*t,Color(0.19,0.18,0.17,0.46*(1.0-t/3)))
	if age < 0.32:
		g.draw_circle(Vector2.ZERO,22+age*190,Color(1,.74,.28,.85*(1.0-age/.32)))
	g.draw_set_transform(Vector2.ZERO)
