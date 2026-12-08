extends Node
## 我方自动运营（最强模式）
## 直接借用游戏自带的 AiBots（原本只驱动电脑国家），每 2 秒让 AI 替玩家国家做一轮。
## 关掉：启动时设环境变量 DF_AUTOPILOT=0；只关资源无限：DF_INF=0

const INTERVAL := 2.0
const CHEAT_TICK := 0.5
const RICH := 9999999

var _acc: float = 0.0
var _cacc: float = 0.0
var _inf: bool = true
var _gw = null
var _on: bool = true
var _logged: bool = false
var _xacc: float = 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.get_environment("DF_AUTOPILOT") == "0":
		_on = false
	if OS.get_environment("DF_INF") == "0":
		_inf = false
	print("[AutoPilot] " + ("启用（2 秒一轮 · 最强模式）" if _on else "已关闭") + (" · 资源无限" if _inf else ""))

func _process(dt: float) -> void:
	if _gw == null:
		_gw = _find_world()
		if _gw == null:
			return
		if not _logged:
			print("[AutoPilot] 已连上世界")
			_logged = true

	# 资源无限：独立于 AI 托管，关掉 AI 也照样补
	if _inf:
		_cacc += dt
		if _cacc >= CHEAT_TICK:
			_cacc = 0.0
			_fill()

	# AI 运营
	if not _on:
		return
	_acc += dt
	if _acc < INTERVAL:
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
	if ai == null:
		return
	if not ai.has_method("_think"):
		return
	_unlock(c)
	_force_persona(ai, c)

	# 临时把"玩家"标记摘掉，让 AI 把我国当普通国家来运营，跑完立刻还原
	var was: bool = bool(c.is_player)
	c.is_player = false
	ai._think(c)          # 军国主义：修建筑 / 征兵 / 防守 / 进攻
	_economy(ai, c)       # 商人通道：补矿场农场工厂电站
	c.is_player = was

	_xacc += INTERVAL
	if _xacc >= 10.0:
		_xacc = 0.0
		var was2: bool = bool(c.is_player)
		c.is_player = false
		if ai.has_method("_take_neutral"):
			ai._take_neutral(c)   # 扩张中立地
		c.is_player = was2


func _fill() -> void:
	if not _inf:
		return
	var gw = _gw
	if gw == null:
		return
	var c = gw.player
	if c == null:
		return
	# 只补玩家自己，敌方一个字节都不动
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
	# 打开游戏自带的"玩家自动指挥"三件套（auto_cmd.gd 只对玩家生效）
	var gw = _gw
	if gw == null:
		return
	var ops = gw.ops
	if ops != null:
		ops.auto_orders[c.id] = true          # 炮兵/烟雾/医疗 自动下令
	var mil = gw.mil
	if mil != null:
		mil.auto_strike[c.id] = 2             # 0=关 1=只打军事 2=打一切
		mil.auto_drones[c.id] = true          # 无人机自动出击


func _force_persona(ai, c) -> void:
	# 军国主义：aggr 0.9、最全兵种表、30 秒一轮（其余人格是 45~120 秒）
	if ai == null:
		return
	if ai.personas == null:
		return
	var cur: Dictionary = ai.personas.get(c.id, {})
	if String(cur.get("id", "")) == "militarist":
		return
	ai.personas[c.id] = AiPersona.by_id("militarist")


func _economy(ai, c) -> void:
	# 临时换成商人人格（trade 0.95，建造表偏经济基建），跑完立刻换回
	if ai == null or ai.personas == null:
		return
	var keep: Dictionary = ai.personas.get(c.id, {})
	ai.personas[c.id] = AiPersona.by_id("trader")
	if ai.has_method("_repair"):
		ai._repair(c)
	if ai.has_method("_build"):
		ai._build(c)
	ai.personas[c.id] = keep
