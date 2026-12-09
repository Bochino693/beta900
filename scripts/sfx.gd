class_name Sfx
extends Node
## =============================================================================
##  Efeitos sonoros e ambientes. Os sons são arquivos OGG em res://audio/sfx/
##  (48 kHz, estéreo, em camadas — gerados por ferramentas/som/gerar.py). Se
##  algum arquivo faltar, a síntese procedural antiga (22 kHz, mono) entra como
##  reserva, então o jogo nunca fica mudo.
##  Uso: Game.sfx.tocar("laser")  ·  Game.sfx.tocar_ambiente("oceano")
##       Game.sfx.iniciar_laco("motor")  ·  Game.sfx.parar_laco("motor")
##  Barramentos: efeitos em "Efeitos", ambientes e laços em "Ambiente".
## =============================================================================

const PASTA := "res://audio/sfx/"
const TAXA := 22050
const VOZES := 24
## Efeitos de um disparo só (os nomes que o jogo usa em tocar()).
const EFEITOS: Array[String] = [
	"laser", "plasma", "laser_inimigo", "explosao", "explosao_grande", "bomba", "impacto", "dano",
	"item", "anel", "menu", "confirmar", "checkpoint", "vitoria", "tink", "alerta", "warp", "giro",
	"braam", "impacto_metal", "sopro", "brilho",
	"trava_mira", "escudo", "canto_baleia", "rugido", "radio_clique", "interface", "mergulho",
]
## Efeitos em laço: tocam até parar_laco() (motor, reentrada, hidrojato, vento).
const LACOS: Array[String] = ["motor", "reentrada", "hidrojato", "vento"]
const AMBIENTES: Array[String] = ["espaco", "nebulosa", "solar", "oceano", "selva", "cidade", "vulcao", "gelo", "deserto", "cristal"]
const VOLUME_AMBIENTE := -9.0

var sons: Dictionary = {}
var sons_laco: Dictionary = {}
var _vozes: Array[AudioStreamPlayer] = []
var _proxima := 0
var _ambiente: AudioStreamPlayer
var _ambiente_nome := ""
var _ambiente_tween: Tween
var _ambientes_cache: Dictionary = {}
var _lacos: Dictionary = {}  ## nome -> AudioStreamPlayer tocando o laço
var _rng := RandomNumberGenerator.new()
var _ultimo_toque: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 1234
	Musica.criar_barramentos()
	for i in VOZES:
		var p := AudioStreamPlayer.new()
		p.bus = &"Efeitos"
		add_child(p)
		_vozes.append(p)
	_ambiente = AudioStreamPlayer.new()
	_ambiente.bus = &"Ambiente"
	_ambiente.volume_db = -60.0
	add_child(_ambiente)
	for nome in EFEITOS:
		var s := _carregar(nome, false)
		sons[nome] = s if s != null else _reserva(nome)
	for nome in LACOS:
		var s := _carregar(nome, true)
		sons_laco[nome] = s if s != null else _reserva(nome)


## Toca um efeito. Evita empilhar o mesmo som no mesmo quadro. Um nome de laço
## (motor, reentrada...) liga o laço em vez de tocar uma vez.
func tocar(nome: String, volume_db: float = 0.0, variacao: float = 0.06) -> void:
	if sons_laco.has(nome):
		iniciar_laco(nome, volume_db)
		return
	if not sons.has(nome):
		return
	var agora := Time.get_ticks_msec()
	if int(_ultimo_toque.get(nome, -1000)) > agora - 30:
		return
	_ultimo_toque[nome] = agora
	var p := _vozes[_proxima]
	_proxima = (_proxima + 1) % _vozes.size()
	p.stream = sons[nome]
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + _rng.randf_range(-variacao, variacao)
	p.play()


## Liga um efeito em laço com fade de entrada. Se já estiver tocando, só ajusta
## volume e tom (bom para o motor acompanhar o turbo: tom 0.8..1.3). Com "dono",
## o laço para sozinho quando esse nó sai da árvore (troca de cena).
func iniciar_laco(nome: String, volume_db: float = 0.0, fade: float = 0.4, tom: float = 1.0, dono: Node = null) -> void:
	if not sons_laco.has(nome):
		return
	var p: AudioStreamPlayer = _lacos.get(nome)
	if p == null:
		p = AudioStreamPlayer.new()
		p.bus = &"Ambiente"
		p.stream = sons_laco[nome]
		p.volume_db = -60.0
		add_child(p)
		_lacos[nome] = p
		if dono != null:
			dono.tree_exiting.connect(_parar_do_dono.bind(nome, p), CONNECT_ONE_SHOT)
	p.pitch_scale = clampf(tom, 0.25, 4.0)
	if p.has_meta("tween"):
		var velho: Tween = p.get_meta("tween")
		if velho != null and velho.is_valid():
			velho.kill()
	if not p.playing:
		p.play(randf() * 0.5)
	var tw := create_tween()
	tw.tween_property(p, "volume_db", volume_db, maxf(fade, 0.01))
	p.set_meta("tween", tw)


## Ajusta volume e tom de um laço que já toca (sem fade).
func ajustar_laco(nome: String, volume_db: float, tom: float = 1.0) -> void:
	var p: AudioStreamPlayer = _lacos.get(nome)
	if p != null and not (p.has_meta("tween") and (p.get_meta("tween") as Tween).is_valid()):
		p.volume_db = volume_db
		p.pitch_scale = clampf(tom, 0.25, 4.0)


func parar_laco(nome: String, fade: float = 0.5) -> void:
	var p: AudioStreamPlayer = _lacos.get(nome)
	if p == null or not is_instance_valid(p):
		return
	_lacos.erase(nome)
	if p.has_meta("tween"):
		var velho: Tween = p.get_meta("tween")
		if velho != null and velho.is_valid():
			velho.kill()
	var tw := create_tween()
	tw.tween_property(p, "volume_db", -60.0, maxf(fade, 0.01))
	tw.tween_callback(p.queue_free)


func _parar_do_dono(nome: String, p: AudioStreamPlayer) -> void:
	if _lacos.get(nome) == p:
		parar_laco(nome, 0.25)


## Para todos os laços (troca de cena, por exemplo).
func parar_lacos(fade: float = 0.3) -> void:
	for nome in _lacos.keys():
		parar_laco(str(nome), fade)


## Troca o som ambiente em loop (espaco, nebulosa, solar, oceano, selva, cidade,
## vulcao, gelo, deserto, cristal) ou "" para silêncio.
func tocar_ambiente(nome: String) -> void:
	if nome == _ambiente_nome:
		return
	_ambiente_nome = nome
	if _ambiente_tween != null and _ambiente_tween.is_valid():
		_ambiente_tween.kill()
	var tw := create_tween()
	tw.tween_property(_ambiente, "volume_db", -60.0, 0.5)
	tw.tween_callback(_trocar_ambiente.bind(nome))
	if nome != "":
		tw.tween_property(_ambiente, "volume_db", VOLUME_AMBIENTE, 1.8)
	_ambiente_tween = tw


func _trocar_ambiente(nome: String) -> void:
	if nome == "":
		_ambiente.stop()
		return
	_ambiente.stream = _obter_ambiente(nome)
	_ambiente.play()


func _obter_ambiente(nome: String) -> AudioStream:
	if _ambientes_cache.has(nome):
		return _ambientes_cache[nome]
	var s := _carregar(nome, true)
	if s == null:
		s = _ambiente_reserva(nome)
	_ambientes_cache[nome] = s
	return s


## Carrega res://audio/sfx/<nome>.ogg (null se não houver).
func _carregar(nome: String, laco: bool) -> AudioStream:
	var caminho := PASTA + nome + ".ogg"
	if not ResourceLoader.exists(caminho):
		return null
	var s := load(caminho) as AudioStream
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = laco
		(s as AudioStreamOggVorbis).loop_offset = 0.0
	return s


# -----------------------------------------------------------------------------
#  Reserva: a síntese procedural (usada só se faltar o arquivo OGG)
# -----------------------------------------------------------------------------
func _reserva(nome: String) -> AudioStreamWAV:
	match nome:
		"laser": return _varredura(1900.0, 420.0, 0.14, 0.5, 0.12)
		"plasma": return _varredura(1100.0, 180.0, 0.2, 0.7, 0.2)
		"laser_inimigo": return _varredura(760.0, 220.0, 0.18, 0.35, 0.05)
		"explosao": return _explosao(0.7, 0.9, 60.0)
		"explosao_grande": return _explosao(1.9, 1.0, 42.0)
		"bomba": return _explosao(2.6, 1.0, 32.0)
		"impacto": return _explosao(0.1, 0.55, 140.0)
		"dano": return _dano()
		"item": return _arpejo([660.0, 880.0, 1320.0, 1760.0], 0.06)
		"anel": return _arpejo([990.0, 1480.0], 0.07)
		"menu": return _arpejo([880.0], 0.04)
		"confirmar": return _arpejo([660.0, 990.0], 0.06)
		"checkpoint": return _arpejo([523.0, 659.0, 784.0, 1046.0], 0.1)
		"vitoria": return _arpejo([587.0, 740.0, 880.0, 1175.0, 880.0, 1175.0, 1480.0], 0.13)
		"tink": return _arpejo([2600.0], 0.035)
		"alerta": return _alerta()
		"warp": return _warp()
		"giro": return _sopro(0.42)
		"braam": return _explosao(3.2, 1.0, 34.0)
		"impacto_metal": return _explosao(0.35, 0.75, 95.0)
		"sopro": return _sopro(0.7)
		"brilho": return _arpejo([1320.0, 1760.0, 2637.0, 3520.0], 0.05)
		"trava_mira": return _arpejo([1568.0, 2093.0], 0.05)
		"escudo": return _varredura(300.0, 1250.0, 0.45, 0.15, 0.0)
		"canto_baleia": return _varredura(160.0, 260.0, 2.2, 0.0, 0.0)
		"rugido": return _explosao(1.6, 0.8, 48.0)
		"radio_clique": return _explosao(0.09, 0.3, 900.0)
		"interface": return _arpejo([1760.0], 0.02)
		"mergulho": return _mergulho()
		"motor": return _laco_ruido(0.03, 55.0, 0.5)
		"reentrada": return _laco_ruido(0.08, 41.0, 0.8)
		"hidrojato": return _laco_ruido(0.012, 70.0, 0.35)
		"vento": return _amb_vento(false)
	return _arpejo([880.0], 0.04)


## Reserva do mergulho: estouro de água abafado e bolhas graves que somem.
func _mergulho() -> AudioStreamWAV:
	var dur := 1.5
	var n := int(dur * TAXA)
	var a := PackedFloat32Array()
	a.resize(n)
	var lp := 0.0
	for i in n:
		var k := float(i) / n
		var corte := lerpf(0.5, 0.03, sqrt(minf(1.0, k * 3.0)))
		lp += (_rng.randf_range(-1.0, 1.0) - lp) * corte
		a[i] = lp * 1.6 * minf(1.0, float(i) / 40.0) * pow(1.0 - k, 1.6)
	for b in 26:
		var u := pow(_rng.randf(), 1.5)
		var ini := int((0.05 + u * 1.2) * TAXA)
		var f0 := _rng.randf_range(150.0, 480.0)
		var tam := int(0.05 * TAXA)
		for i in tam:
			if ini + i >= n:
				break
			var t := float(i) / TAXA
			var kk := float(i) / tam
			a[ini + i] += sin(TAU * f0 * (1.0 + kk * 0.8) * t) * (1.0 - kk) * 0.12 * (1.0 - u)
	return _para_wav(a)


## Reserva dos laços: ruído escuro com um ronco grave, fechando sem estalo.
func _laco_ruido(corte: float, tom: float, vol: float) -> AudioStreamWAV:
	var dur := 4.0
	var n := int(dur * TAXA)
	var a := _ruido_em_loop(n, corte)
	for i in n:
		var t := float(i) / TAXA
		a[i] = (a[i] * 3.0 + sin(TAU * tom * t) * 0.25) * vol
	return _para_wav(a, true)


func _para_wav(a: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(a.size() * 2)
	for i in a.size():
		bytes.encode_s16(i * 2, int(clampf(a[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = TAXA
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = a.size()
	return w


func _varredura(f0: float, f1: float, dur: float, quadrada: float, ruido: float) -> AudioStreamWAV:
	var n := int(dur * TAXA)
	var a := PackedFloat32Array()
	a.resize(n)
	var fase := 0.0
	for i in n:
		var k := float(i) / n
		var f := lerpf(f0, f1, sqrt(k))
		fase = fmod(fase + f / TAXA, 1.0)
		var s := lerpf(sin(fase * TAU), 1.0 if fase < 0.5 else -1.0, quadrada)
		s += _rng.randf_range(-1.0, 1.0) * ruido * (1.0 - k)
		var env := minf(1.0, float(i) / 50.0) * pow(1.0 - k, 2.0)
		a[i] = s * env * 0.45
	return _para_wav(a)


func _explosao(dur: float, volume: float, f_boom: float) -> AudioStreamWAV:
	var n := int(dur * TAXA)
	var a := PackedFloat32Array()
	a.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	var fase := 0.0
	for i in n:
		var t := float(i) / TAXA
		var k := float(i) / n
		var corte := lerpf(0.6, 0.04, sqrt(k))
		lp += (_rng.randf_range(-1.0, 1.0) - lp) * corte
		lp2 += (lp - lp2) * corte
		fase = fmod(fase + lerpf(f_boom * 1.8, f_boom * 0.5, k) / TAXA, 1.0)
		var boom := sin(fase * TAU) * exp(-t * 4.0 / dur)
		var env := minf(1.0, float(i) / 30.0) * pow(1.0 - k, 1.5)
		a[i] = (lp2 * 2.2 + boom * 0.8) * env * volume
	return _para_wav(a)


func _dano() -> AudioStreamWAV:
	var dur := 0.32
	var n := int(dur * TAXA)
	var a := PackedFloat32Array()
	a.resize(n)
	var fase := 0.0
	for i in n:
		var k := float(i) / n
		fase = fmod(fase + lerpf(220.0, 70.0, k) / TAXA, 1.0)
		var s := (1.0 if fase < 0.5 else -1.0) * 0.5 + _rng.randf_range(-1.0, 1.0) * 0.5 * (1.0 - k)
		a[i] = s * pow(1.0 - k, 2.0) * 0.6
	return _para_wav(a)


func _arpejo(freqs: Array, nota: float) -> AudioStreamWAV:
	var n_nota := int(nota * TAXA)
	var cauda := int(0.12 * TAXA)
	var n := n_nota * freqs.size() + cauda
	var a := PackedFloat32Array()
	a.resize(n)
	for j in freqs.size():
		var f := float(freqs[j])
		var ini := j * n_nota
		var dur_nota := n_nota + cauda
		for i in dur_nota:
			var idx := ini + i
			if idx >= n:
				break
			var t := float(i) / TAXA
			var env := minf(1.0, float(i) / 40.0) * exp(-t * 14.0)
			a[idx] += (sin(TAU * f * t) * 0.7 + sin(TAU * f * 2.0 * t) * 0.2) * env * 0.4
	return _para_wav(a)


func _alerta() -> AudioStreamWAV:
	var dur := 1.6
	var n := int(dur * TAXA)
	var a := PackedFloat32Array()
	a.resize(n)
	var fase := 0.0
	for i in n:
		var t := float(i) / TAXA
		var f := 740.0 if int(t / 0.2) % 2 == 0 else 520.0
		fase = fmod(fase + f / TAXA, 1.0)
		var s := sin(fase * TAU) * 0.6 + (1.0 if fase < 0.5 else -1.0) * 0.25
		var env := minf(1.0, t * 30.0) * minf(1.0, (dur - t) * 6.0)
		a[i] = s * env * 0.4
	return _para_wav(a)


func _warp() -> AudioStreamWAV:
	var dur := 1.8
	var n := int(dur * TAXA)
	var a := PackedFloat32Array()
	a.resize(n)
	var fase := 0.0
	var lp := 0.0
	for i in n:
		var k := float(i) / n
		fase = fmod(fase + lerpf(60.0, 900.0, k * k) / TAXA, 1.0)
		lp += (_rng.randf_range(-1.0, 1.0) - lp) * lerpf(0.05, 0.5, k)
		var env := minf(1.0, k * 8.0) * pow(1.0 - k, 0.7)
		a[i] = (sin(fase * TAU) * 0.5 + lp * 0.8) * env * 0.5
	return _para_wav(a)


func _sopro(dur: float) -> AudioStreamWAV:
	var n := int(dur * TAXA)
	var a := PackedFloat32Array()
	a.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var k := float(i) / n
		var corte := 0.05 + 0.25 * sin(k * PI)
		lp += (_rng.randf_range(-1.0, 1.0) - lp) * corte
		lp2 += (lp - lp2) * corte
		a[i] = (lp - lp2) * 2.5 * sin(k * PI)
	return _para_wav(a)


# -----------------------------------------------------------------------------
#  Reserva: ambientes sintetizados (só se faltar o OGG)
# -----------------------------------------------------------------------------
func _ambiente_reserva(nome: String) -> AudioStreamWAV:
	var w: AudioStreamWAV
	match nome:
		"oceano":
			w = _amb_oceano()
		"selva":
			w = _amb_selva()
		"nebulosa":
			w = _amb_espaco(1.5)
		"cidade":
			w = _amb_cidade()
		"cristal":
			w = _amb_cristal()
		"vulcao":
			w = _amb_vulcao()
		"gelo":
			w = _amb_vento(false)
		"deserto":
			w = _amb_vento(true)
		"solar":
			w = _amb_solar()
		_:
			w = _amb_espaco(1.0)
	return w


## Ruído suave que fecha o loop sem estalo (crossfade entre fim e começo).
func _ruido_em_loop(n: int, corte: float) -> PackedFloat32Array:
	var m := int(0.5 * TAXA)
	var b := PackedFloat32Array()
	b.resize(n + m)
	var lp := 0.0
	var lp2 := 0.0
	for i in n + m:
		lp += (_rng.randf_range(-1.0, 1.0) - lp) * corte
		lp2 += (lp - lp2) * corte
		b[i] = lp2
	var a := PackedFloat32Array()
	a.resize(n)
	for i in n:
		if i < m:
			var k := float(i) / m
			a[i] = b[i] * k + b[n + i] * (1.0 - k)
		else:
			a[i] = b[i]
	return a


func _amb_espaco(brilho: float) -> AudioStreamWAV:
	var dur := 8.0
	var n := int(dur * TAXA)
	var a := _ruido_em_loop(n, 0.02)
	for i in n:
		var t := float(i) / TAXA
		var lfo := 0.5 + 0.5 * sin(TAU * t / dur)
		var lfo2 := 0.5 + 0.5 * sin(TAU * t * 2.0 / dur + 1.0)
		var s := sin(TAU * 55.0 * t) * 0.3
		s += sin(TAU * 82.5 * t) * 0.18 * lfo
		s += sin(TAU * 110.125 * t) * 0.1 * lfo2
		s += sin(TAU * 164.875 * t) * 0.05 * (1.0 - lfo) * brilho
		s += sin(TAU * 220.25 * t) * 0.035 * lfo * brilho
		a[i] = s * 0.55 + a[i] * 1.2
	return _para_wav(a, true)


## Cristalis: zumbido grave em quinta e sinos de cristal soltos (parciais
## inarmônicos), que dão a volta no fim do loop sem corte.
func _amb_cristal() -> AudioStreamWAV:
	var dur := 8.0
	var n := int(dur * TAXA)
	var a := _ruido_em_loop(n, 0.01)
	for i in n:
		var t := float(i) / TAXA
		var lfo := 0.5 + 0.5 * sin(TAU * t / dur)
		var s := sin(TAU * 55.0 * t) * 0.22 + sin(TAU * 82.5 * t) * 0.14 * lfo
		s += sin(TAU * 330.0 * t + sin(TAU * t * 0.5) * 2.0) * 0.025 * (1.0 - lfo)
		a[i] = s * 0.55 + a[i] * 0.8
	var notas := [880.0, 987.77, 1174.66, 1318.51, 1567.98, 1760.0]
	var parciais := [[1.0, 1.0], [2.76, 0.45], [5.4, 0.22], [8.93, 0.1]]
	for b in 14:
		var ini := int(_rng.randf_range(0.0, dur) * TAXA)
		var f0: float = notas[_rng.randi() % notas.size()]
		var vol := _rng.randf_range(0.025, 0.06)
		var tam := int(2.4 * TAXA)
		for k in tam:
			var t := float(k) / TAXA
			var v := 0.0
			for pr in parciais:
				v += sin(TAU * f0 * float(pr[0]) * t) * float(pr[1]) * exp(-t * (1.6 + float(pr[0]) * 0.9))
			var j := (ini + k) % n
			a[j] += v * vol * minf(1.0, t * 400.0)
	return _para_wav(a, true)


func _amb_oceano() -> AudioStreamWAV:
	var dur := 8.0
	var n := int(dur * TAXA)
	var a := _ruido_em_loop(n, 0.012)
	for i in n:
		var t := float(i) / TAXA
		var lfo := 0.5 + 0.5 * sin(TAU * t / dur)
		var baleia_f := 180.0 * t - (60.0 * dur / TAU) * cos(TAU * t / dur)
		var baleia := sin(TAU * baleia_f) * pow(maxf(0.0, sin(TAU * t / dur)), 3.0) * 0.12
		var s := sin(TAU * 41.25 * t) * 0.35 + sin(TAU * 61.875 * t) * 0.15 * lfo + baleia
		a[i] = s * 0.6 + a[i] * 3.0
	# bolhas
	for b in 28:
		var ini := int(_rng.randf_range(0.1, dur - 0.3) * TAXA)
		var f0 := _rng.randf_range(350.0, 700.0)
		var len_b := int(0.06 * TAXA)
		for i in len_b:
			var t := float(i) / TAXA
			var k := float(i) / len_b
			a[ini + i] += sin(TAU * f0 * (1.0 + k * 1.8) * t) * (1.0 - k) * 0.08
	return _para_wav(a, true)


func _amb_selva() -> AudioStreamWAV:
	var dur := 8.0
	var n := int(dur * TAXA)
	var a := _ruido_em_loop(n, 0.03)
	for i in n:
		var t := float(i) / TAXA
		var lfo := 0.5 + 0.5 * sin(TAU * t / dur)
		var s := sin(TAU * 65.0 * t) * 0.12 + sin(TAU * 97.5 * t) * 0.05 * lfo
		# insetos: zumbido agudo pulsando
		var inseto := sin(TAU * 4100.0 * t) * (0.5 + 0.5 * sin(TAU * 31.0 * t)) * 0.02 * (0.5 + 0.5 * sin(TAU * 3.0 * t / dur))
		a[i] = s + inseto + a[i] * 1.6
	# pássaros
	for b in 10:
		var ini := int(_rng.randf_range(0.2, dur - 0.6) * TAXA)
		var f0 := _rng.randf_range(1800.0, 3000.0)
		var len_b := int(_rng.randf_range(0.12, 0.3) * TAXA)
		var fase := 0.0
		for i in len_b:
			var k := float(i) / len_b
			fase += (f0 * (1.0 + 0.35 * sin(k * PI * 3.0)) + 120.0 * sin(float(i) / TAXA * TAU * 28.0)) / TAXA
			a[ini + i] += sin(TAU * fase) * sin(k * PI) * 0.06
	return _para_wav(a, true)


## Ferrum: zumbido elétrico da fábrica, marteladas metálicas e chiado de vapor.
func _amb_cidade() -> AudioStreamWAV:
	var dur := 8.0
	var n := int(dur * TAXA)
	var a := _ruido_em_loop(n, 0.018)
	for i in n:
		var t := float(i) / TAXA
		var lfo := 0.5 + 0.5 * sin(TAU * t / dur)
		var zumbido := sin(TAU * 50.0 * t) * 0.16 + sin(TAU * 100.0 * t) * 0.07 + sin(TAU * 150.0 * t) * 0.03 * lfo
		var maquina := sin(TAU * 36.75 * t) * 0.2 * (0.6 + 0.4 * sin(TAU * t * 4.0 / dur))
		a[i] = zumbido + maquina + a[i] * 2.2
	# marteladas (metal ressoando), em ritmo de fábrica
	for b in 16:
		var ini := int((0.25 + b * 0.5 + _rng.randf_range(-0.02, 0.02)) * TAXA)
		var f0 := 620.0 if b % 4 != 3 else 410.0
		var len_b := int(0.35 * TAXA)
		for i in len_b:
			if ini + i >= n:
				break
			var t := float(i) / TAXA
			var env := exp(-t * 14.0)
			var s := sin(TAU * f0 * t) * 0.6 + sin(TAU * f0 * 2.76 * t) * 0.3 + sin(TAU * f0 * 5.4 * t) * 0.15
			a[ini + i] += s * env * 0.09
	# vapor escapando
	for v in 3:
		var ini := int(_rng.randf_range(0.3, dur - 1.6) * TAXA)
		var len_v := int(1.1 * TAXA)
		var hp := 0.0
		var prev := 0.0
		for i in len_v:
			var k := float(i) / len_v
			var r := _rng.randf_range(-1.0, 1.0)
			hp = 0.6 * (hp + r - prev)
			prev = r
			a[ini + i] += hp * sin(k * PI) * 0.07
	return _para_wav(a, true)


## Ígnea: ronco grave da terra, lava borbulhando e estalos de crosta esfriando.
func _amb_vulcao() -> AudioStreamWAV:
	var dur := 8.0
	var n := int(dur * TAXA)
	var a := _ruido_em_loop(n, 0.008)
	for i in n:
		var t := float(i) / TAXA
		var lfo := 0.5 + 0.5 * sin(TAU * t / dur)
		var lfo2 := 0.5 + 0.5 * sin(TAU * t * 3.0 / dur + 0.7)
		var s := sin(TAU * 32.0 * t) * 0.32 * (0.6 + 0.4 * lfo)
		s += sin(TAU * 48.0 * t) * 0.16 * lfo2
		s += sin(TAU * 24.0 * t + sin(TAU * 0.5 * t) * 2.0) * 0.12
		a[i] = s * 0.6 + a[i] * 3.4
	# bolhas de lava (graves)
	for b in 22:
		var ini := int(_rng.randf_range(0.1, dur - 0.4) * TAXA)
		var f0 := _rng.randf_range(70.0, 140.0)
		var len_b := int(0.18 * TAXA)
		for i in len_b:
			var t := float(i) / TAXA
			var k := float(i) / len_b
			a[ini + i] += sin(TAU * f0 * (1.0 + k * 0.9) * t) * (1.0 - k) * (1.0 - k) * 0.16
	# estalos de rocha
	for e in 30:
		var ini := int(_rng.randf_range(0.05, dur - 0.1) * TAXA)
		var len_e := int(0.025 * TAXA)
		for i in len_e:
			var k := float(i) / len_e
			a[ini + i] += _rng.randf_range(-1.0, 1.0) * (1.0 - k) * 0.12
	return _para_wav(a, true)


## Vento em rajadas lentas. Gelo: assobio fino e frio; deserto: mais grave,
## com areia chiando nas rajadas.
func _amb_vento(quente: bool) -> AudioStreamWAV:
	var dur := 8.0
	var n := int(dur * TAXA)
	var a := _ruido_em_loop(n, 0.035 if quente else 0.05)
	var areia := _ruido_em_loop(n, 0.35) if quente else PackedFloat32Array()
	for i in n:
		var t := float(i) / TAXA
		var rajada := 0.6 + 0.4 * sin(TAU * t / 4.0 + sin(TAU * t / 2.0))
		var s := a[i] * (3.2 if quente else 4.0) * rajada
		if quente:
			s += areia[i] * 0.9 * maxf(0.0, rajada - 0.75) * 4.0
			s += sin(TAU * 55.0 * t) * 0.08
		else:
			var f := 760.0 + 120.0 * sin(TAU * t / 8.0)
			s += sin(TAU * f * t + sin(TAU * t * 0.25) * 3.0) * 0.03 * rajada * rajada
		a[i] = s
	return _para_wav(a, true)


## Tempestade solar: ronco grave da estrela, chiado de plasma e estalos.
func _amb_solar() -> AudioStreamWAV:
	var dur := 8.0
	var n := int(dur * TAXA)
	var a := _ruido_em_loop(n, 0.02)
	for i in n:
		var t := float(i) / TAXA
		var lfo := 0.5 + 0.5 * sin(TAU * t / dur)
		var s := sin(TAU * 36.0 * t) * 0.3 * (0.7 + 0.3 * lfo)
		s += sin(TAU * 54.0 * t + sin(TAU * 0.25 * t) * 1.5) * 0.14
		a[i] = s * 0.6 + a[i] * 2.2 * (0.6 + 0.4 * lfo)
	for e in 26:
		var ini := int(_rng.randf_range(0.05, dur - 0.1) * TAXA)
		var tam := int(0.03 * TAXA)
		for i in tam:
			var k := float(i) / tam
			a[ini + i] += _rng.randf_range(-1.0, 1.0) * (1.0 - k) * (1.0 - k) * 0.1
	return _para_wav(a, true)
