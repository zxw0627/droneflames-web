extends Node
## 我方自动运营（v7 · 稳定优先）
## 复用游戏自带 AiBots，五层保护避免卡死：
##   1) 低水位补货：资源掉到 100 万以下才写一次，绝不每帧改数值
##      （每帧写 money 会让建造面板无限重算，点建造就卡死）
##   2) FPS 自保：连续 5 秒低于 26 帧 → 降级（停经济/扩张/打击/无人机）
##   3) 自适应间隔：一轮超过 90ms 就拉长（4s → 12s），跑得快再收回
##   4) 双通道分轮：奇数轮军事（_think），偶数轮经济（trader 人格 _build）
##   5) 火力分级：正常 auto_strike=1（只打军事），降级时=0
## 关掉 AI：DF_AUTOPILOT=0；只关资源：DF_INF=0

const INTERVAL_MIN := 4.0
const INTERVAL_MAX := 12.0
const BUDGET_MS := 90.0
const CHEAT_TICK := 2.0
const KEEP := 1000000
const MISSILE_KEEP := 200
const NEUTRAL_EVERY := 6
const FPS_LOW := 26.0
const FPS_HOLD := 5.0

var _acc: float = 0.0
var _cacc: float = 0.0
var _inf: bool = true
var _gw = null
var _on: bool = true
var _logged: bool = false
var _iv: float = INTERVAL_MIN
var _round: int = 0
var _last_time: float = -1.0
var _slow_t: float = 0.0
var _degraded: bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.get_environment("DF_AUTOPILOT") == "0":
		_on = false
	if OS.get_environment("DF_INF") == "0":
		_inf = false
	print("[AutoPilot] " + ("启用（自适应 4~12 秒 · 稳定模式）" if _on else "已关闭") + (" · 资源补给" if _inf else ""))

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

	# 帧率自保：连续掉帧就降级
	var fps: float = float(Engine.get_frames_per_second())
	if fps > 1.0 and fps < FPS_LOW:
		_slow_t += dt
	else:
		_slow_t = max(0.0, _slow_t - dt * 1.5)
	if not _degraded and _slow_t >= FPS_HOLD:
		_degraded = true
		_iv = INTERVAL_MAX
		print("[AutoPilot] 检测到掉帧，已降级（停经济/扩张/打击）")
	elif _degraded and _slow_t <= 0.5 and fps >= FPS_LOW + 6.0:
		_degraded = false
		print("[AutoPilot] 帧率恢复，解除降级")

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

	# 暂停/菜单里时间不走，就别烧 CPU
	var t: float = float(gw.game_time)
	if t == _last_time:
		return
	_last_time = t

	_round += 1
	var t0: int = Time.get_ticks_msec()

	_unlock(c)
	var was: bool = bool(c.is_player)
	c.is_player = false

	if _degraded:
		if _round % 2 == 1:
			_force_persona(ai, c)
			ai._think(c)
	else:
		if _round % 2 == 1:
			_force_persona(ai, c)
			ai._think(c)              # 军事：修建筑 / 征兵 / 防守 / 进攻
		else:
			_economy(ai, c)           # 经济：repair + build（商人人格）
		if _round % NEUTRAL_EVERY == 0 and ai.has_method("_take_neutral"):
			ai._take_neutral(c)       # 扩张中立地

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
	# 低水位补货：只有掉到 KEEP 以下才写一次。
	# 每帧改 money 会让建造面板被资源变更事件刷爆 → 点建造就卡死。
	if c.money < KEEP:
		c.money = KEEP
	if c.metal < KEEP:
		c.metal = KEEP
	if c.wood < KEEP:
		c.wood = KEEP
	if c.oil < KEEP:
		c.oil = KEEP
	if c.titanium < KEEP:
		c.titanium = KEEP
	if c.precious < KEEP:
		c.precious = KEEP
	if c.food < KEEP:
		c.food = KEEP
	if c.goods < KEEP:
		c.goods = KEEP
	if c.fuel < KEEP:
		c.fuel = KEEP
	# 导弹只在打空时补
	for i in range(c.missile_stock.size()):
		if c.missile_stock[i] < MISSILE_KEEP:
			c.missile_stock[i] = MISSILE_KEEP

func _unlock(c) -> void:
	var gw = _gw
	if gw == null:
		return
	var ops = gw.ops
	if ops != null:
		ops.auto_orders[c.id] = true
	var mil = gw.mil
	if mil != null:
		# 降级时把自动打击和无人机全关，省掉弹幕与寻路的开销
		mil.auto_strike[c.id] = 0 if _degraded else 1
		mil.auto_drones[c.id] = not _degraded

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
