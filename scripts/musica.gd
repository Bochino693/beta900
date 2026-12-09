class_name Musica
extends Node
## =============================================================================
##  Trilha sonora. As faixas são OGG Vorbis em res://audio/musica/ (geradas por
##  ferramentas/som/gerar.py), tocadas em streaming e carregadas numa thread
##  para não engasgar a troca de cena. Troca com crossfade entre dois tocadores;
##  cada faixa volta ao início do seu laço (loop_offset) sem emenda.
##  Uso: Game.musica.tocar("mapa"), Game.musica.chefe(), Game.musica.vitoria()
##
##  Barramentos criados por código: "Musica", "Efeitos", "Ambiente" e "Voz"
##  (a voz é de voz.gd; aqui só se reserva o nome). Um compressor no barramento
##  da música escuta a Voz (sidechain) e abaixa a trilha quando alguém fala.
## =============================================================================

const PASTA := "res://audio/musica/"
const BARRAMENTOS: Array[String] = ["Musica", "Efeitos", "Ambiente", "Voz"]
const VOLUME_PADRAO := {"volume_musica": 0.7, "volume_efeitos": 1.0}
## Ganho fixo de cada barramento (dB) antes do volume escolhido pelo jogador.
const GANHO_BASE := {"Musica": -2.0, "Efeitos": 0.0, "Ambiente": -2.0, "Voz": 0.0}

## Início do laço (s) de cada faixa — tabela gerada por ferramentas/som/gerar.py
## a partir de loops.json. Faixas fora dela tocam uma vez (vitória, derrota).
# <lacos>
const LACOS := {
	"arcade": 0.0,
	"arenaria": 2.5,
	"aventura": 0.0,
	"chefe": 0.0,
	"chefe_final": 0.0,
	"cinematica": 0.0,
	"creditos": 0.0,
	"cristalis": 0.0,
	"ferrum": 0.0,
	"glacialis": 0.0,
	"ignea": 5.714292,
	"mapa": 0.0,
	"neridia": 5.454542,
	"portal": 0.0,
	"prologo": 6.666667,
	"rota": 0.0,
	"rota_guerra": 0.0,
	"titulo": 10.0,
	"verdania": 0.0,
	"zenite": 0.0,
}
# </lacos>

## Faixa de cada fase (planetas e rotas). O resto cai em "rota".
const FAIXA_DA_FASE := {
	"neridia": "neridia", "verdania": "verdania", "ferrum": "ferrum", "ignea": "ignea",
	"glacialis": "glacialis", "arenaria": "arenaria", "cristalis": "cristalis", "zenite": "zenite",
	"rota_portal": "portal", "rota_cinturao": "rota", "rota_nebulosa": "rota", "rota_glacial": "rota",
	"rota_cinzas": "rota_guerra", "rota_deserto": "rota_guerra", "rota_cristal": "rota_guerra",
}

var atual := ""  ## faixa pedida por último ("" = silêncio)
var _antes_do_chefe := ""
var _tocadores: Array[AudioStreamPlayer] = []
var _ativo := 0
var _tweens: Array = [null, null]
var _pedido := ""  ## caminho carregando em thread
var _fade_pedido := 1.5
var _depois := ""  ## faixa que entra quando uma faixa sem laço termina


static func faixa_da_fase(id: String) -> String:
	return str(FAIXA_DA_FASE.get(id, "rota"))


## Cria os barramentos (uma vez; quem chegar primeiro cria) e o ducking da voz.
static func criar_barramentos() -> void:
	for nome in BARRAMENTOS:
		if AudioServer.get_bus_index(nome) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, nome)
			AudioServer.set_bus_send(i, "Master")
	var im := AudioServer.get_bus_index("Musica")
	for k in AudioServer.get_bus_effect_count(im):
		if AudioServer.get_bus_effect(im, k) is AudioEffectCompressor:
			return
	var c := AudioEffectCompressor.new()
	c.sidechain = &"Voz"
	c.threshold = -32.0
	c.ratio = 3.0
	c.attack_us = 25000.0
	c.release_ms = 450.0
	c.gain = 0.0
	AudioServer.add_bus_effect(im, c)


## Aplica os volumes salvos em Game.config (0..1) aos barramentos.
static func aplicar_volumes(config: Dictionary) -> void:
	criar_barramentos()
	var vm := clampf(float(config.get("volume_musica", VOLUME_PADRAO["volume_musica"])), 0.0, 1.0)
	var ve := clampf(float(config.get("volume_efeitos", VOLUME_PADRAO["volume_efeitos"])), 0.0, 1.0)
	for par in [["Musica", vm], ["Efeitos", ve], ["Ambiente", ve]]:
		var i := AudioServer.get_bus_index(str(par[0]))
		var v := float(par[1])
		AudioServer.set_bus_mute(i, v <= 0.001)
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.001)) + float(GANHO_BASE[str(par[0])]))


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	criar_barramentos()
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = &"Musica"
		p.volume_db = -80.0
		add_child(p)
		p.finished.connect(_ao_terminar.bind(i))
		_tocadores.append(p)
	set_process(false)


## Toca a faixa "nome" com crossfade de "fade" segundos ("" para em silêncio).
## Pedir a faixa que já está tocando não reinicia nada.
func tocar(nome: String, fade: float = 1.5) -> void:
	if nome == atual and (nome == "" or _tocadores[_ativo].playing or _pedido != ""):
		return
	atual = nome
	_depois = ""
	if nome == "":
		_pedido = ""
		_sumir(_ativo, fade)
		return
	var caminho := PASTA + nome + ".ogg"
	if not ResourceLoader.exists(caminho):
		_pedido = ""
		_sumir(_ativo, fade)
		return
	_fade_pedido = fade
	if ResourceLoader.has_cached(caminho):
		_pedido = ""
		_comecar(load(caminho) as AudioStream, fade)
		return
	_pedido = caminho
	if ResourceLoader.load_threaded_request(caminho) != OK:
		_pedido = ""
		_comecar(load(caminho) as AudioStream, fade)
		return
	set_process(true)


func parar(fade: float = 1.0) -> void:
	tocar("", fade)


## Música de chefe (guarda a da fase para depois). final: o Imperador em Zênite.
func chefe(final: bool = false) -> void:
	if atual != "chefe" and atual != "chefe_final":
		_antes_do_chefe = atual
	tocar("chefe_final" if final else "chefe", 0.5)


## Volta à música de antes do chefe (se houver).
func fim_chefe(fade: float = 2.0) -> void:
	if _antes_do_chefe != "":
		tocar(_antes_do_chefe, fade)
	_antes_do_chefe = ""


## Fanfarra de vitória; quando acaba, a música da fase volta devagar.
func vitoria() -> void:
	var volta := _antes_do_chefe if _antes_do_chefe != "" else (atual if atual != "chefe" and atual != "chefe_final" else "")
	_antes_do_chefe = ""
	tocar("vitoria", 0.25)
	_depois = volta


## Lamento curto de derrota (e silêncio depois).
func derrota() -> void:
	_antes_do_chefe = ""
	tocar("derrota", 0.4)


func _process(_delta: float) -> void:
	if _pedido == "":
		set_process(false)
		return
	var estado := ResourceLoader.load_threaded_get_status(_pedido)
	if estado == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	var caminho := _pedido
	_pedido = ""
	set_process(false)
	if estado == ResourceLoader.THREAD_LOAD_LOADED:
		var s := ResourceLoader.load_threaded_get(caminho) as AudioStream
		if caminho == PASTA + atual + ".ogg":
			_comecar(s, _fade_pedido)


func _comecar(s: AudioStream, fade: float) -> void:
	if s == null:
		return
	var nome := s.resource_path.get_file().get_basename()
	if s is AudioStreamOggVorbis:
		var o := s as AudioStreamOggVorbis
		o.loop = LACOS.has(nome)
		o.loop_offset = float(LACOS.get(nome, 0.0))
	var velho := _ativo
	_ativo = 1 - _ativo
	var p := _tocadores[_ativo]
	_matar_tween(_ativo)
	p.stream = s
	p.volume_db = -80.0 if fade > 0.0 else 0.0
	p.play()
	if fade > 0.0:
		_tweens[_ativo] = _rampa(p, 0.0, 1.0, fade)
	_sumir(velho, fade)


func _sumir(i: int, fade: float) -> void:
	var p := _tocadores[i]
	_matar_tween(i)
	if not p.playing:
		return
	if fade <= 0.0:
		p.stop()
		return
	var de := db_to_linear(p.volume_db)
	var tw := _rampa(p, de, 0.0, fade * de)
	tw.tween_callback(p.stop)
	_tweens[i] = tw


## Rampa de volume linear (soa natural; uma rampa em dB some de repente).
func _rampa(p: AudioStreamPlayer, de: float, ate: float, dur: float) -> Tween:
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: p.volume_db = linear_to_db(maxf(v, 0.0001)), de, ate, maxf(dur, 0.01))
	return tw


func _matar_tween(i: int) -> void:
	var tw: Tween = _tweens[i]
	if tw != null and tw.is_valid():
		tw.kill()
	_tweens[i] = null


func _ao_terminar(i: int) -> void:
	if i != _ativo:
		return
	var proxima := _depois
	_depois = ""
	atual = ""
	if proxima != "":
		tocar(proxima, 2.5)
