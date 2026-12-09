class_name Voz
extends Node
## =============================================================================
##  Vozes das transmissões e das cinemáticas (Game.voz, criado pelo Game).
##
##  Voz.falar(titulo, texto) descobre quem fala pelo título
##  (Retrato.id_do_titulo), monta o texto falado (Voz.texto_falado: o nome que
##  o jogador digitou nunca é falado) e a chave do arquivo: os 12 primeiros
##  hex do md5 do texto falado.
##    - Se existir audio/vozes/<chave>.ogg, toca no barramento "Voz",
##      interrompendo a fala anterior, e a música abaixa (barramento
##      "Musica": o compressor com sidechain da Musica faz isso; sem ele, um
##      ganho com transição suave). A boca segue a envoltória gravada ao
##      lado do áudio (<chave>.boca.json, 50 quadros/s, feita por
##      ferramentas/voz/gerar_vozes.py) no ponto exato da reprodução; sem ela,
##      um analisador de espectro no barramento "Voz".
##      O ala tem duas vozes (Caio Moreno, se o jogador é mulher; Ayla Moreno,
##      se é homem), então as falas dele ficam em audio/vozes/<voz>/<chave>.ogg.
##    - Sem arquivo, a boca segue um ritmo de sílabas sintético (~13
##      sílabas/s, micro-pausas nas vírgulas e nos pontos, boca fechando nas
##      consoantes p/b/m) e a duração é estimada.
##  Os bustos leem a boca com boca_de(id); as caixas de texto acompanham a fala
##  com caracteres_visiveis(n) e esperam falando_agora(dono) acabar.
##
##  ferramentas/voz/extrair_falas.py reproduz texto_falado() e a chave para
##  listar todas as falas do jogo em ferramentas/voz/falas.json.
## =============================================================================

const BARRAMENTO := "Voz"
const BARRAMENTO_MUSICA := "Musica"
const DIR_AUDIO := "res://audio/vozes/"
const SILABAS_POR_S := 13.0
## Quanto a música abaixa enquanto uma voz gravada toca.
const DUCK_DB := -8.0
## Abaixa a música também no ritmo sintético (sem áudio)? Sem som, não.
const DUCK_SEM_AUDIO := false
## Personagens cuja voz depende do gênero escolhido pelo jogador.
const VOZES_DUPLAS := ["ala", "piloto"]

## Personagem falando agora ("" = ninguém), como em Retrato.FALANTES.
var quem := ""
## Texto falado agora e a chave do arquivo dele.
var texto := ""
var chave := ""
## Áudio tocando ("" = ritmo de sílabas sintético).
var arquivo := ""
## Duração da fala atual (do áudio ou estimada), em segundos.
var duracao := 0.0
## Abertura da boca agora (0..1).
var amplitude := 0.0
## Quem pediu a fala: se ele sair da árvore, a fala acaba.
var dono: Node = null

var _player: AudioStreamPlayer
var _falando := false
var _t := 0.0
var _escala_t := 1.0
var _sil_ini := PackedFloat32Array()
var _sil_fim := PackedFloat32Array()
var _sil_abre := PackedFloat32Array()
var _sil_fecha := PackedFloat32Array()
var _sil_car := PackedInt32Array()
var _k := 0
var _total_car := 1
var _duck := 0.0
var _efeito_duck: AudioEffectAmplify
var _analisador: AudioEffectSpectrumAnalyzerInstance
## Envoltória da boca do áudio atual (0..255 por quadro) e quadros por segundo.
var _boca := PackedByteArray()
var _boca_fps := 50.0
## Posição do áudio no quadro anterior e há quanto tempo ela não anda.
var _pos_ult := -1.0
var _pos_parado := 0.0

static var _nomes_ala := {}
## --voz_log: escreve no console cada fala (quem, chave, arquivo, duração).
var _log := false


## Barramento "Voz" (a Musica o cria junto com os outros; se faltar, cria
## aqui) com um analisador de espectro: a boca usa quando o áudio não tem
## envoltória (.boca.json).
static func criar_barramento() -> int:
	var i := AudioServer.get_bus_index(BARRAMENTO)
	if i < 0:
		AudioServer.add_bus()
		i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, BARRAMENTO)
		AudioServer.set_bus_send(i, "Master")
	for e in AudioServer.get_bus_effect_count(i):
		if AudioServer.get_bus_effect(i, e) is AudioEffectSpectrumAnalyzer:
			return i
	var an := AudioEffectSpectrumAnalyzer.new()
	an.buffer_length = 0.1
	an.fft_size = AudioEffectSpectrumAnalyzer.FFT_SIZE_512
	AudioServer.add_bus_effect(i, an)
	return i


func _ready() -> void:
	# a fala pausa junto com o jogo (o Game roda sempre)
	process_mode = Node.PROCESS_MODE_PAUSABLE
	criar_barramento()
	_player = AudioStreamPlayer.new()
	_player.bus = BARRAMENTO
	_player.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_player)
	_efeito_duck = AudioEffectAmplify.new()
	_efeito_duck.volume_db = 0.0
	aplicar_volume()
	var g := _game()
	_log = g != null and (g.get("args") as Dictionary).has("voz_log")


func _exit_tree() -> void:
	# ao sair do jogo: solta o áudio já (o servidor de áudio não segura o stream)
	parar()
	if _player != null:
		_player.stream = null


## Volume do barramento "Voz" pela opção "Vozes" (Game.config["volume_voz"], 0..1).
func aplicar_volume() -> void:
	var i := criar_barramento()
	var g := _game()
	var v := 1.0
	if g != null:
		v = float((g.get("config") as Dictionary).get("volume_voz", 1.0))
	AudioServer.set_bus_volume_db(i, linear_to_db(clampf(v, 0.0001, 1.0)))
	AudioServer.set_bus_mute(i, v <= 0.001)


## Fala 'texto' (exibido ou cru) com a voz de quem o título indica. Para a
## fala anterior. Devolve a duração (0 = ninguém com voz nesse título).
## 'quem_' força o personagem; 'dono_' encerra a fala quando sair da árvore.
func falar(titulo: String, texto_exibido: String, dono_: Node = null, quem_: String = "") -> float:
	parar()
	var id := quem_ if quem_ != "" else Retrato.id_do_titulo(titulo)
	if id == "":
		return 0.0
	var genero := _genero_piloto()
	var falado := texto_falado(_cru_de(texto_exibido), genero)
	if falado.strip_edges() == "":
		return 0.0
	quem = id
	texto = falado
	chave = chave_de(falado)
	dono = dono_
	_t = 0.0
	_k = 0
	_pos_ult = -1.0
	_pos_parado = 0.0
	amplitude = 0.0
	_total_car = maxi(1, falado.length())
	var estimada := _planejar(falado)
	duracao = estimada
	_escala_t = 1.0
	arquivo = ""
	var caminho := caminho_audio(id, chave, genero)
	var stream := _carregar(caminho)
	_boca = PackedByteArray()
	if stream != null:
		arquivo = caminho
		_player.stream = stream
		_player.play()
		duracao = maxf(stream.get_length(), 0.1)
		# o texto segue a fala gravada: o ritmo das sílabas estica até a duração do áudio
		estimada = _planejar(falado, duracao)
		_escala_t = duracao / maxf(estimada, 0.1)
		_ler_boca(caminho)
		_analisador = null
		var b := AudioServer.get_bus_index(BARRAMENTO)
		for e in AudioServer.get_bus_effect_count(b):
			if AudioServer.get_bus_effect(b, e) is AudioEffectSpectrumAnalyzer:
				_analisador = AudioServer.get_bus_effect_instance(b, e) as AudioEffectSpectrumAnalyzerInstance
				break
	_falando = true
	if _log:
		print("VOZ %s %s %s %.1fs \"%s\"" % [id, chave, arquivo if arquivo != "" else "(sem áudio: ritmo sintético)",
				duracao, falado.left(50)])
	return duracao


## Interrompe a fala atual.
func parar() -> void:
	if _player != null and _player.playing:
		_player.stop()
	_falando = false
	quem = ""
	arquivo = ""
	dono = null
	amplitude = 0.0


## A fala pedida por 'dono_' (ou qualquer fala, com null) ainda está tocando?
func falando_agora(dono_: Node = null) -> bool:
	return _falando and (dono_ == null or dono_ == dono)


## Segundos que faltam da fala atual.
func restante() -> float:
	return maxf(0.0, duracao - _t) if _falando else 0.0


## Abertura da boca (0..1) se a Voz está falando como 'id'; senão -1.
## "imperadores" fala pelos três bustos imperador_N ao mesmo tempo (coro).
func boca_de(id: String) -> float:
	if not _falando or id == "":
		return -1.0
	if id == quem or (quem == "imperadores" and id.begins_with("imperador")):
		return amplitude
	return -1.0


## Quantos dos 'total' caracteres do texto exibido já foram falados: a caixa
## de texto aparece no ritmo da fala, parando nas pausas.
func caracteres_visiveis(total: int) -> int:
	if not _falando:
		return total
	var t := _tempo_fala() / _escala_t
	var car := 0
	var i := _k
	while i < _sil_ini.size() and _sil_ini[i] <= t:
		i += 1
	if i > 0:
		car = _sil_car[i - 1]
	return clampi(int(round(float(total) * float(car) / float(_total_car))), 0, total)


func _process(delta: float) -> void:
	if _falando:
		if dono != null and (not is_instance_valid(dono) or not dono.is_inside_tree()):
			parar()
	if _falando:
		# relógio da fala em tempo real (o áudio não segue Engine.time_scale)
		_t += delta / maxf(Engine.time_scale, 0.05)
		if arquivo != "":
			var pos := _player.get_playback_position() if _player.playing else _pos_ult
			if pos != _pos_ult:
				_pos_ult = pos
				_pos_parado = 0.0
			else:
				_pos_parado += delta
			amplitude = _amplitude_audio(delta)
			# acaba com o áudio; se o áudio parou antes (sem placa de som, ou
			# capturas com quadros fixos, em que o áudio corre no relógio da
			# parede), a boca e o texto seguem a envoltória pelo relógio da fala
			if _t >= duracao + 0.1 or (not _player.playing and _t >= duracao - 0.35):
				_falando = false
		else:
			amplitude = _amplitude_sintetica(_t)
			if _t >= duracao:
				_falando = false
		if not _falando:
			quem = ""
			amplitude = 0.0
	# música mais baixa durante a fala (transição suave)
	var alvo := DUCK_DB if _falando and (arquivo != "" or DUCK_SEM_AUDIO) else 0.0
	if not is_equal_approx(_duck, alvo):
		_duck = move_toward(_duck, alvo, delta * (40.0 if alvo < _duck else 14.0))
		_aplicar_duck()


## Tempo da fala agora: a posição do que está saindo no alto-falante, se há
## áudio andando; senão (sem placa de som, driver "Dummy"), o relógio da fala.
func _tempo_fala() -> float:
	if arquivo != "" and _player.playing and _pos_parado < 0.25 and _pos_ult > 0.0:
		return maxf(0.0, _pos_ult + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency())
	return _t


func _amplitude_audio(delta: float) -> float:
	var bruta := 0.0
	if _boca.size() > 0:
		var f := _tempo_fala() * _boca_fps
		var i := clampi(int(f), 0, _boca.size() - 1)
		var j := mini(i + 1, _boca.size() - 1)
		bruta = lerpf(float(_boca[i]), float(_boca[j]), clampf(f - float(i), 0.0, 1.0)) / 255.0
		if f >= float(_boca.size()):
			bruta = 0.0
		var kb := 30.0 if bruta > amplitude else 18.0
		return lerpf(amplitude, bruta, minf(1.0, delta * kb))
	if _analisador != null:
		var m := _analisador.get_magnitude_for_frequency_range(90.0, 4000.0)
		var db := linear_to_db(maxf(maxf(m.x, m.y), 0.000001))
		bruta = clampf((db + 52.0) / 34.0, 0.0, 1.0)
	# abre rápido e fecha um pouco mais devagar
	var k := 22.0 if bruta > amplitude else 12.0
	return lerpf(amplitude, bruta, minf(1.0, delta * k))


## Boca do ritmo sintético: cada sílaba abre da consoante até a vogal e
## fecha para a consoante seguinte (toda nas bilabiais p/b/m, em parte nas
## outras); nas pausas, fechada.
func _amplitude_sintetica(t: float) -> float:
	var n := _sil_ini.size()
	while _k < n and _sil_fim[_k] <= t:
		_k += 1
	if _k >= n or t < _sil_ini[_k]:
		return 0.0
	var ini := _sil_ini[_k]
	var u := (t - ini) / maxf(_sil_fim[_k] - ini, 0.001)
	var pico := _sil_abre[_k]
	var de := _sil_fecha[_k] * pico
	var para := 0.0
	if _k + 1 < n and _sil_ini[_k + 1] - _sil_fim[_k] < 0.03:
		para = _sil_fecha[_k + 1] * _sil_abre[_k + 1]
	if u < 0.4:
		return lerpf(de, pico, smoothstep(0.0, 0.4, u))
	if u < 0.65:
		return pico
	return lerpf(pico, para, smoothstep(0.65, 1.0, u))


func _aplicar_duck() -> void:
	var b := AudioServer.get_bus_index(BARRAMENTO_MUSICA)
	if b < 0:
		return
	var tem := false
	for e in AudioServer.get_bus_effect_count(b):
		var ef := AudioServer.get_bus_effect(b, e)
		if ef is AudioEffectCompressor and (ef as AudioEffectCompressor).sidechain == StringName(BARRAMENTO):
			return  # a trilha já abaixa sozinha (compressor com sidechain na Voz, scripts/musica.gd)
		if ef == _efeito_duck:
			tem = true
			break
	if not tem:
		if is_zero_approx(_duck):
			return
		AudioServer.add_bus_effect(b, _efeito_duck)
	_efeito_duck.volume_db = _duck


# -----------------------------------------------------------------------------
#  Ritmo de sílabas sintético
# -----------------------------------------------------------------------------
const _VOGAIS := "aeiouáéíóúâêôãõàüy"
const _PAUSAS := {",": 0.2, ";": 0.28, ":": 0.28, "—": 0.24, "–": 0.24, ".": 0.42, "!": 0.42, "?": 0.42,
	"…": 0.55, "\n": 0.3, "(": 0.1, ")": 0.12}


## Monta a linha do tempo das sílabas de 'falado'. Devolve a duração.
## Com 'alvo' > 0 (duração do áudio gravado), as sílabas esticam ou encolhem
## para a fala inteira durar 'alvo' (as pausas da pontuação ficam).
func _planejar(falado: String, alvo: float = 0.0) -> float:
	_sil_ini.clear()
	_sil_fim.clear()
	_sil_abre.clear()
	_sil_fecha.clear()
	_sil_car.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(falado)
	var sil: Array = []  # [peso, abertura, fechamento, car] ou [-pausa, car]
	var s := falado.to_lower()
	var i := 0
	var n := s.length()
	while i < n:
		var ch := s[i]
		if _letra(ch) or _digito(ch):
			# uma palavra: letras e dígitos, hífen/apóstrofo entre letras
			# ("vespa-rainha") e ponto/vírgula entre dígitos ("4.000")
			var j := i
			var tem_digito := false
			while j < n:
				var c := s[j]
				if _letra(c) or _digito(c):
					tem_digito = tem_digito or _digito(c)
					j += 1
					continue
				var prox := s[j + 1] if j + 1 < n else ""
				if prox != "" and (c == "." or c == ",") and _digito(s[j - 1]) and _digito(prox):
					j += 1
					continue
				if prox != "" and (c == "-" or c == "'") and _letra(prox):
					j += 1
					continue
				break
			_silabas_palavra(s.substr(i, j - i), tem_digito, j, sil, rng)
			i = j
			continue
		if ch == "." and i + 2 < n and s[i + 1] == "." and s[i + 2] == ".":
			sil.append([-0.55, i + 3])
			i += 3
			continue
		if _PAUSAS.has(ch):
			sil.append([-float(_PAUSAS[ch]), i + 1])
		i += 1
	# tempo: as sílabas somam n/13 s; as pausas entram por cima
	var peso_total := 0.0
	var n_sil := 0
	for e in sil:
		if float(e[0]) > 0.0:
			peso_total += float(e[0])
			n_sil += 1
	var por_peso := (float(n_sil) / SILABAS_POR_S) / maxf(peso_total, 0.001)
	var total := _montar_tempo(sil, por_peso)
	if alvo > 0.0 and peso_total > 0.0:
		var pausas := total - peso_total * por_peso - 0.25
		var falar_s := maxf(alvo - 0.25 - pausas, alvo * 0.35)
		total = _montar_tempo(sil, falar_s / peso_total)
	return total


func _montar_tempo(sil: Array, por_peso: float) -> float:
	_sil_ini.clear()
	_sil_fim.clear()
	_sil_abre.clear()
	_sil_fecha.clear()
	_sil_car.clear()
	var t := 0.1
	var pausa_antes := true
	for e in sil:
		if float(e[0]) < 0.0:
			if not pausa_antes or _sil_ini.size() == 0:
				t += -float(e[0])
			else:
				t += -float(e[0]) * 0.5
			pausa_antes = true
			if _sil_car.size() > 0:
				_sil_car[_sil_car.size() - 1] = int(e[1])
			continue
		var d := float(e[0]) * por_peso
		_sil_ini.append(t)
		_sil_fim.append(t + d)
		_sil_abre.append(float(e[1]))
		_sil_fecha.append(0.0 if pausa_antes else float(e[2]))
		_sil_car.append(int(e[3]))
		t += d
		pausa_antes = false
	return t + 0.15


func _silabas_palavra(p: String, numero: bool, fim: int, sil: Array, rng: RandomNumberGenerator) -> void:
	if numero:
		var digitos := 0
		for c in p:
			if _digito(c):
				digitos += 1
		for k in clampi(digitos * 2, 2, 10):
			sil.append([1.0, rng.randf_range(0.55, 0.85), 0.3, fim])
		return
	# núcleos vocálicos (uma vogal ou ditongo por sílaba; vogal acentuada
	# ao lado de outra vogal = hiato, duas sílabas)
	var nucleos: Array = []  # [abertura, bilabial antes, acentuada]
	var i := 0
	var n := p.length()
	var antes := ""
	while i < n:
		if not _vogal(p[i]):
			antes += p[i]
			i += 1
			continue
		var j := i
		var grupo := ""
		while j < n and _vogal(p[j]):
			grupo += p[j]
			j += 1
		var partes: Array = [grupo]
		if grupo.length() >= 2:
			for q in range(1, grupo.length()):
				if grupo[q] in "áéíóú" or (grupo[q - 1] in "áéíóú" and grupo[q] in "aeo"):
					partes = [grupo.substr(0, q), grupo.substr(q)]
					break
		for k in partes.size():
			var g: String = partes[k]
			var bil := k == 0 and (antes.ends_with("p") or antes.ends_with("b") or antes.ends_with("m")
				or antes.ends_with("pr") or antes.ends_with("br") or antes.ends_with("pl") or antes.ends_with("bl"))
			nucleos.append([_abertura(g), bil, _acentuada(g)])
		antes = ""
		i = j
	if nucleos.is_empty():
		nucleos.append([0.5, false, false])
	# sílaba tônica: a acentuada; senão a penúltima (terminação em a/e/o/s/m)
	var tonica := nucleos.size() - 1
	var marcada := false
	for k in nucleos.size():
		if nucleos[k][2]:
			tonica = k
			marcada = true
	if not marcada and nucleos.size() > 1:
		var ult := p[n - 1]
		if ult in "aeosm":
			tonica = nucleos.size() - 2
	for k in nucleos.size():
		var peso := 1.0
		if k == tonica:
			peso = 1.35
		elif k == nucleos.size() - 1:
			peso = 1.1
		peso *= rng.randf_range(0.85, 1.15)
		var abre: float = nucleos[k][0] * rng.randf_range(0.82, 1.05) * (1.12 if k == tonica else 1.0)
		var fecha := 0.0 if nucleos[k][1] else rng.randf_range(0.18, 0.35)
		sil.append([peso, clampf(abre, 0.15, 1.0), fecha, fim])


static func _abertura(g: String) -> float:
	var a := 0.4
	for c in g:
		match c:
			"a", "á", "à", "â":
				a = maxf(a, 1.0)
			"ã":
				a = maxf(a, 0.8)
			"é", "ó":
				a = maxf(a, 0.85)
			"e", "o", "ê", "ô", "õ":
				a = maxf(a, 0.68)
			"i", "í", "y":
				a = maxf(a, 0.42)
			"u", "ú", "ü":
				a = maxf(a, 0.38)
	return a


static func _acentuada(g: String) -> bool:
	for c in g:
		if c in "áéíóúâêôãõ":
			return true
	return false


static func _vogal(c: String) -> bool:
	return _VOGAIS.contains(c)


static func _letra(c: String) -> bool:
	var u := c.unicode_at(0)
	return (u >= 97 and u <= 122) or (u >= 65 and u <= 90) or (u >= 0xC0 and u <= 0x24F)


static func _digito(c: String) -> bool:
	var u := c.unicode_at(0)
	return u >= 48 and u <= 57


## Número de sílabas de um texto (o mesmo cálculo do ritmo sintético).
static func silabas(texto_: String) -> int:
	var v := Voz.new()
	v._planejar(texto_)
	var n := v._sil_ini.size()
	v.free()
	return n


## Duração estimada da fala de 'texto_' sem áudio (s).
static func duracao_estimada(texto_: String) -> float:
	var v := Voz.new()
	var d := v._planejar(texto_)
	v.free()
	return d


# -----------------------------------------------------------------------------
#  Texto falado, chave e arquivo
# -----------------------------------------------------------------------------
## Texto que o personagem fala, a partir do texto cru da história (com
## {NOME}, {ALA}, {masc|fem} e [masc|fem], como em Game.txt()):
##   "Tenente {NOME}" -> "Tenente"; os outros {NOME} -> "Tenente" (o nome
##   digitado pelo jogador nunca é falado); {ALA} -> nome fixo do ala;
##   {masc|fem} segue o gênero do piloto e [masc|fem] o do ala, como em
##   Game.txt(); rubricas entre colchetes sem "|" ("[SINAL PERDIDO]") saem.
## 'genero' = "homem"/"mulher" do piloto ("" = o do jogo salvo).
static func texto_falado(cru: String, genero: String = "") -> String:
	if genero == "":
		genero = _genero_piloto()
	var fem := genero == "mulher"
	var s := cru
	s = _re("(?i)\\b(tenente)\\s+\\{NOME\\}").sub(s, "$1", true)
	s = s.replace("{NOME}", "Tenente").replace("{ALA}", nome_ala(genero))
	s = _escolher(s, "\\{([^{}|]*)\\|([^{}|]*)\\}", fem)
	s = _escolher(s, "\\[([^\\[\\]|]*)\\|([^\\[\\]|]*)\\]", not fem)
	s = _re("\\[[^\\[\\]|]*\\]").sub(s, "", true)
	s = _re("[ \\t]+([,.!?;:…])").sub(s, "$1", true)
	s = _re("[ \\t]{2,}").sub(s, " ", true)
	return s.strip_edges()


## Chave do arquivo de voz: os 12 primeiros hex do md5 (UTF-8) do texto falado.
static func chave_de(falado: String) -> String:
	return falado.md5_text().substr(0, 12)


## Voz de quem fala: o ala e o piloto têm uma voz por gênero.
static func voz_de(id: String, genero: String = "") -> String:
	if genero == "":
		genero = _genero_piloto()
	if id == "ala":
		return nome_ala(genero).to_lower().replace(" ", "_")
	if id == "piloto":
		return "piloto_" + genero
	return id


## Caminho do áudio de uma fala.
static func caminho_audio(id: String, chave_: String, genero: String = "") -> String:
	if id in VOZES_DUPLAS:
		return DIR_AUDIO + voz_de(id, genero) + "/" + chave_ + ".ogg"
	return DIR_AUDIO + chave_ + ".ogg"


## Nome fixo do ala quando o piloto é 'genero' (Game.PILOTOS).
static func nome_ala(genero: String) -> String:
	if _nomes_ala.is_empty():
		var sc: Script = load("res://scripts/game.gd")
		var pil: Dictionary = sc.get_script_constant_map().get("PILOTOS", {})
		for g in ["homem", "mulher"]:
			var outro := "mulher" if g == "homem" else "homem"
			_nomes_ala[g] = str((pil.get(outro, {}) as Dictionary).get("ala_nome", ""))
	return str(_nomes_ala.get(genero, ""))


static func _genero_piloto() -> String:
	var g := _game()
	if g != null and g.has_method("piloto"):
		return str(g.call("piloto"))
	return "homem"


static func _escolher(s: String, padrao: String, fem: bool) -> String:
	var re := _re(padrao)
	var saida := ""
	var ini := 0
	for m in re.search_all(s):
		saida += s.substr(ini, m.get_start() - ini) + (m.get_string(2) if fem else m.get_string(1))
		ini = m.get_end()
	return saida + s.substr(ini)


static var _regex := {}


static func _re(padrao: String) -> RegEx:
	if not _regex.has(padrao):
		var re := RegEx.new()
		re.compile(padrao)
		_regex[padrao] = re
	return _regex[padrao]


## Texto cru de um texto já exibido: o Game guarda o cru de cada Game.txt();
## um texto com {NOME}/{ALA}/[a|b] já é cru. Como rede de segurança, o nome
## do jogador que sobrar vira "Tenente".
func _cru_de(exibido: String) -> String:
	var g := _game()
	if g != null:
		var memo: Variant = g.get("txt_cru")
		if memo is Dictionary and (memo as Dictionary).has(exibido):
			return str(memo[exibido])
		# textos montados de vários Game.txt() ("abissal" + "\n\n" + missão)
		if memo is Dictionary and exibido.contains("\n\n"):
			var partes := exibido.split("\n\n")
			var todas := true
			for k in partes.size():
				if (memo as Dictionary).has(partes[k]):
					partes[k] = str(memo[partes[k]])
				else:
					todas = false
			if todas:
				return "\n\n".join(partes)
	if exibido.contains("{") or _re("\\[[^\\[\\]|]*\\|[^\\[\\]|]*\\]").search(exibido) != null:
		return exibido
	if g != null and g.has_method("nome_piloto"):
		var nome := str(g.call("nome_piloto")).strip_edges()
		if nome != "":
			var esc := _escapar(nome)
			var s := _re("(?i)(?<![\\p{L}\\p{N}])(tenente)\\s+" + esc + "(?![\\p{L}\\p{N}])").sub(exibido, "$1 {NOME}", true)
			return _re("(?i)(?<![\\p{L}\\p{N}])" + esc + "(?![\\p{L}\\p{N}])").sub(s, "{NOME}", true)
	return exibido


static func _escapar(s: String) -> String:
	var saida := ""
	for c in s:
		if "\\^$.|?*+()[]{}/-".contains(c):
			saida += "\\"
		saida += c
	return saida


## Lê <áudio>.boca.json (gerar_vozes.py): {"fps": 50, "boca": "hex, um byte por quadro"}.
func _ler_boca(caminho_ogg: String) -> void:
	var p := caminho_ogg.get_basename() + ".boca.json"
	if not FileAccess.file_exists(p):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
	if not (d is Dictionary):
		return
	_boca_fps = maxf(1.0, float((d as Dictionary).get("fps", 50.0)))
	var hexa := str((d as Dictionary).get("boca", ""))
	var n := hexa.length() / 2
	_boca.resize(n)
	for k in n:
		_boca[k] = ("0x" + hexa.substr(k * 2, 2)).hex_to_int()


static func _carregar(caminho: String) -> AudioStream:
	if ResourceLoader.exists(caminho):
		# fora do cache: cada fala é lida uma vez e solta quando acaba
		return ResourceLoader.load(caminho, "", ResourceLoader.CACHE_MODE_IGNORE) as AudioStream
	if FileAccess.file_exists(caminho):
		return AudioStreamOggVorbis.load_from_file(caminho)
	return null


static func _game() -> Node:
	var ml := Engine.get_main_loop()
	if ml is SceneTree:
		return (ml as SceneTree).root.get_node_or_null("Game")
	return null
