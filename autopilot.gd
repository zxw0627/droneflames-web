extends Node
## 我方自动运营（v5 · 稳定优先）
## 复用游戏自带 AiBots，但加了三层保护，避免大战后期压死主线程：
##   1) 自适应间隔：一轮跑太久自动拉长（4s → 12s），跑得快再收回来
##   2) 双通道分轮：奇数轮军事（_think），偶数轮经济（trader 人格 _build）
##   3) 火力降级：auto_strike 用 1（只打军事目标），不再打一切
## 关掉：DF_AUTOPILOT=0；只关资源：DF_INF=0

const INTERVAL_MIN := 4.0
const INTERVAL_MAX := 12.0
const BUDGET_MS := 90.0
const CHEAT_TICK := 1.0
const RICH := 9999999
const NEUTRAL_EVERY := 6

var _acc: float = 0.0
var _cacc: float = 0.0
var _inf: bool = true
var _gw = null
var _on: bool = true
var _logged: bool = false
var _iv: float = INTERVAL_MIN
var _round: int = 0
var _last_time: float = -1.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.get_environment("DF_AUTOPILOT") == "0":
		_on = false
	if OS.get_environment("DF_INF") == "0":
		_inf = false
	print("[AutoPilot] " + ("启用（自适应 4~12 秒 · 稳定模式）" if _on else "已关闭") + (" · 资源无限" if _inf else ""))

func _process(dt: float) -> void:
	if _gw == null:
		_gw = _find_world()
		if _gw == null:
			return
		if not _logged:
			print("[AutoPilot] 已连上世界")
			_logged = true

	if _inf:
		_cacc += dt
		if _cacc >= CHEAT_TICK:
			_cacc = 0.0
			_fill()

	if not _on:
		return
	_acc += dt
	if _acc < _iv:
		return
	_acc = 0.0
	_step()

func _find_world():
	var cs: Node = get_tree().current_scene
	if cs == null:
		return null
	var w = cs.get("world")
	if w != null:
		return w
	for ch in cs.get_children():
		var w2 = ch.get("world")
		if w2 != null:
			return w2
	return null

func _step() -> void:
	var gw = _gw
	if gw == null:
		return
	var c = gw.player
	if c == null:
		return
	if bool(c.eliminated):
		return
	var ai = gw.ai
	if ai == null or not ai.has_method("_think"):
		return

	# 时间没走（暂停/菜单）就别烧 CPU
	var t: float = float(gw.game_time)
	if t == _last_time:
		return
	_last_time = t

	_round += 1
	var t0: int = Time.get_ticks_msec()

	_unlock(c)
	var was: bool = bool(c.is_player)
	c.is_player = false

	if _round % 2 == 1:
		_force_persona(ai, c)
		ai._think(c)                 # 军事：修建筑 / 征兵 / 防守 / 进攻
	else:
		_economy(ai, c)              # 经济：repair + build（商人人格）

	if _round % NEUTRAL_EVERY == 0 and ai.has_method("_take_neutral"):
		ai._take_neutral(c)          # 扩张中立地

	c.is_player = was

	# 自适应：一轮太贵就拉长间隔，太快就慢慢收回
	var cost: float = float(Time.get_ticks_msec() - t0)
	if cost > BUDGET_MS:
		_iv = min(INTERVAL_MAX, _iv + 1.0)
	elif cost < BUDGET_MS * 0.35:
		_iv = max(INTERVAL_MIN, _iv - 0.5)

func _fill() -> void:
	if not _inf:
		return
	var gw = _gw
	if gw == null:
		return
	var c = gw.player
	if c == null:
		return
	c.money = RICH
	c.metal = RICH
	c.wood = RICH
	c.oil = RICH
	c.titanium = RICH
	c.precious = RICH
	c.food = RICH
	c.goods = RICH
	c.fuel = RICH
	c.power_cap = RICH
	for i in range(c.missile_stock.size()):
		c.missile_stock[i] = RICH

func _unlock(c) -> void:
	var gw = _gw
	if gw == null:
		return
	var ops = gw.ops
	if ops != null:
		ops.auto_orders[c.id] = true
	var mil = gw.mil
	if mil != null:
		mil.auto_strike[c.id] = 1
		mil.auto_drones[c.id] = true

func _force_persona(ai, c) -> void:
	if ai == null or ai.personas == null:
		return
	var cur: Dictionary = ai.personas.get(c.id, {})
	if String(cur.get("id", "")) == "militarist":
		return
	ai.personas[c.id] = AiPersona.by_id("militarist")

func _economy(ai, c) -> void:
	if ai == null or ai.personas == null:
		return
	var keep: Dictionary = ai.personas.get(c.id, {})
	ai.personas[c.id] = AiPersona.by_id("trader")
	if ai.has_method("_repair"):
		ai._repair(c)
	if ai.has_method("_build"):
		ai._build(c)
	ai.personas[c.id] = keep
