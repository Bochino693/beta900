class_name GameData
## =============================================================================
##  Dados do jogo: planetas, rotas espaciais, fases e inimigos.
##  Para criar conteúdo novo, comece por aqui.
## =============================================================================

# Camadas de colisão (bits)
const CAMADA_JOGADOR := 1
const CAMADA_INIMIGO := 2
const CAMADA_OBSTACULO := 4
const CAMADA_ITEM := 8

## Planetas do mapa de navegação. "fase" = id da fase jogável ("" = ainda não existe).
const PLANETAS := {
	"neridia": {
		"nome": "Nerídia", "titulo": "Planeta do Mar",
		"descricao": "Um oceano sem fim. A fase inteira acontece debaixo d'água.",
		"pos": Vector3(3200, 150, -2600), "raio": 300.0,
		"requisito": "", "fase": "neridia", "em_breve": false,
		"visual": {
			"agua_funda": Color(0.01, 0.05, 0.22), "agua_rasa": Color(0.04, 0.42, 0.62),
			"praia": Color(0.85, 0.8, 0.6), "terra_a": Color(0.2, 0.55, 0.3), "terra_b": Color(0.35, 0.45, 0.3),
			"topo": Color(0.85, 0.9, 0.9), "atmosfera": Color(0.3, 0.7, 1.0),
			"nivel_mar": 0.66, "escala": 2.0, "gelo": 0.12, "lava": 0.0, "semente": Vector3(3.1, 7.7, 1.3),
			"nuvens": 0.55, "cor_nuvem": Color(1, 1, 1), "aneis": false, "cor_anel": Color(1, 1, 1),
		},
	},
	"verdania": {
		"nome": "Verdânia", "titulo": "Planeta Selvagem",
		"descricao": "Selvas gigantes, insetos colossais e cânions cobertos de vida.",
		"pos": Vector3(-2800, -200, -5200), "raio": 340.0,
		"requisito": "rota_cinturao", "fase": "verdania", "em_breve": false,
		"visual": {
			"agua_funda": Color(0.02, 0.12, 0.15), "agua_rasa": Color(0.1, 0.4, 0.35),
			"praia": Color(0.55, 0.5, 0.25), "terra_a": Color(0.1, 0.42, 0.08), "terra_b": Color(0.05, 0.25, 0.05),
			"topo": Color(0.45, 0.4, 0.3), "atmosfera": Color(0.55, 0.95, 0.6),
			"nivel_mar": 0.36, "escala": 2.6, "gelo": 0.05, "lava": 0.0, "semente": Vector3(9.2, 1.4, 5.5),
			"nuvens": 0.7, "cor_nuvem": Color(0.95, 1.0, 0.95), "aneis": false, "cor_anel": Color(1, 1, 1),
		},
	},
	"ferrum": {
		"nome": "Ferrum", "titulo": "Planeta dos Robôs",
		"descricao": "Mundo-fábrica, lar da Legião Ferrum. Voe ao lado da Cidade do Grande Soldador.",
		"pos": Vector3(-6200, 300, 800), "raio": 310.0,
		"requisito": "rota_nebulosa", "fase": "ferrum", "em_breve": false,
		"visual": {
			"agua_funda": Color(0.35, 0.1, 0.02), "agua_rasa": Color(1.0, 0.5, 0.1),
			"praia": Color(0.12, 0.11, 0.11), "terra_a": Color(0.3, 0.3, 0.32), "terra_b": Color(0.17, 0.17, 0.19),
			"topo": Color(0.55, 0.56, 0.6), "atmosfera": Color(1.0, 0.6, 0.3),
			"nivel_mar": 0.3, "escala": 3.6, "gelo": 0.0, "lava": 0.55, "semente": Vector3(7.3, 3.9, 6.1),
			"nuvens": 0.35, "cor_nuvem": Color(0.42, 0.37, 0.33), "aneis": true, "cor_anel": Color(0.62, 0.58, 0.52),
		},
	},
	"ignea": {
		"nome": "Ígnea", "titulo": "Planeta Vulcânico",
		"descricao": "Rios de lava e tempestades de cinzas. (Em construção)",
		"pos": Vector3(-3500, 300, 6100), "raio": 260.0,
		"requisito": "rota_cinzas", "fase": "", "em_breve": true,
		"visual": {
			"agua_funda": Color(0.6, 0.12, 0.02), "agua_rasa": Color(1.0, 0.45, 0.05),
			"praia": Color(0.2, 0.08, 0.05), "terra_a": Color(0.12, 0.09, 0.08), "terra_b": Color(0.2, 0.15, 0.13),
			"topo": Color(0.35, 0.3, 0.28), "atmosfera": Color(1.0, 0.45, 0.15),
			"nivel_mar": 0.42, "escala": 3.0, "gelo": 0.0, "lava": 1.0, "semente": Vector3(1.9, 4.4, 8.8),
			"nuvens": 0.25, "cor_nuvem": Color(0.35, 0.3, 0.3), "aneis": false, "cor_anel": Color(1, 1, 1),
		},
	},
	"glacialis": {
		"nome": "Glacialis", "titulo": "Planeta de Gelo",
		"descricao": "Cavernas de cristal de gelo e nevascas eternas. (Em breve)",
		"pos": Vector3(2600, 500, 7050), "raio": 280.0,
		"requisito": "rota_glacial", "fase": "", "em_breve": true,
		"visual": {
			"agua_funda": Color(0.1, 0.25, 0.45), "agua_rasa": Color(0.45, 0.75, 0.9),
			"praia": Color(0.8, 0.88, 0.95), "terra_a": Color(0.85, 0.9, 0.97), "terra_b": Color(0.65, 0.75, 0.88),
			"topo": Color(1, 1, 1), "atmosfera": Color(0.6, 0.85, 1.0),
			"nivel_mar": 0.4, "escala": 2.4, "gelo": 0.45, "lava": 0.0, "semente": Vector3(6.6, 2.1, 0.4),
			"nuvens": 0.45, "cor_nuvem": Color(1, 1, 1), "aneis": false, "cor_anel": Color(1, 1, 1),
		},
	},
	"arenaria": {
		"nome": "Arenária", "titulo": "Planeta Deserto",
		"descricao": "Dunas cor de ferrugem e ruínas de uma civilização antiga. (Em breve)",
		"pos": Vector3(7500, -350, 2700), "raio": 320.0,
		"requisito": "rota_deserto", "fase": "", "em_breve": true,
		"visual": {
			"agua_funda": Color(0.4, 0.2, 0.1), "agua_rasa": Color(0.6, 0.35, 0.18),
			"praia": Color(0.85, 0.6, 0.35), "terra_a": Color(0.8, 0.5, 0.25), "terra_b": Color(0.65, 0.35, 0.18),
			"topo": Color(0.95, 0.8, 0.6), "atmosfera": Color(1.0, 0.75, 0.45),
			"nivel_mar": 0.18, "escala": 2.2, "gelo": 0.04, "lava": 0.0, "semente": Vector3(2.2, 8.1, 3.3),
			"nuvens": 0.1, "cor_nuvem": Color(1.0, 0.9, 0.8), "aneis": true, "cor_anel": Color(0.9, 0.75, 0.55),
		},
	},
	"cristalis": {
		"nome": "Cristalis", "titulo": "Planeta de Cristal",
		"descricao": "Um mundo inteiro feito de cristais que cantam. (Em breve)",
		"pos": Vector3(8860, 600, -1560), "raio": 380.0,
		"requisito": "rota_cristal", "fase": "", "em_breve": true,
		"visual": {
			"agua_funda": Color(0.15, 0.02, 0.3), "agua_rasa": Color(0.5, 0.2, 0.8),
			"praia": Color(0.4, 0.9, 0.9), "terra_a": Color(0.2, 0.6, 0.7), "terra_b": Color(0.6, 0.3, 0.8),
			"topo": Color(0.95, 0.85, 1.0), "atmosfera": Color(0.8, 0.5, 1.0),
			"nivel_mar": 0.5, "escala": 3.4, "gelo": 0.0, "lava": 0.0, "semente": Vector3(5.5, 5.5, 9.9),
			"nuvens": 0.2, "cor_nuvem": Color(0.9, 0.8, 1.0), "aneis": true, "cor_anel": Color(0.7, 0.6, 1.0),
		},
	},
}

## Rotas espaciais (fases entre um planeta e outro). Aparecem como portais.
const ROTAS := {
	"rota_cinturao": {
		"nome": "Cinturão de Ferro", "de": "neridia", "para": "verdania",
		"requisito": "neridia", "fase": "rota_cinturao", "em_breve": false,
	},
	"rota_nebulosa": {
		"nome": "Nebulosa Carmesim", "de": "verdania", "para": "ferrum",
		"requisito": "verdania", "fase": "rota_nebulosa", "em_breve": false,
	},
	"rota_cinzas": {
		"nome": "Corredor das Cinzas", "de": "ferrum", "para": "ignea",
		"requisito": "ferrum", "fase": "", "em_breve": true,
	},
	"rota_glacial": {
		"nome": "Corredor Gelado", "de": "ignea", "para": "glacialis",
		"requisito": "ignea", "fase": "", "em_breve": true,
	},
	"rota_deserto": {
		"nome": "Tempestade Solar", "de": "glacialis", "para": "arenaria",
		"requisito": "glacialis", "fase": "", "em_breve": true,
	},
	"rota_cristal": {
		"nome": "Fenda Prismática", "de": "arenaria", "para": "cristalis",
		"requisito": "arenaria", "fase": "", "em_breve": true,
	},
}

## Fases jogáveis. "volta_para" = planeta onde a nave aparece ao concluir.
const FASES := {
	"neridia": {
		"nome": "Nerídia", "subtitulo": "Abismo Azul", "tipo": "oceano",
		"comprimento": 4300.0, "velocidade": 42.0, "chefe": "TALASSOR, O REI DOS MARES", "volta_para": "neridia",
		"imperador": "Imperador dos Abismos, tirano de Nerídia",
		"fala": "\"EU SOU O OCEANO! CURVEM-SE DIANTE DO MEU TRIDENTE!\"",
		"povo": "Nerídios",
		"missao": "Talassor, um titã que se coroou Rei dos Mares, tomou Nerídia com seu tridente e aprisionou o povo-coral, os Nerídios, em bolhas-prisão espalhadas pelo cânion. Estoure as bolhas para libertá-los e enfrente o tirano no fundo do abismo!",
		"libertacao": "Talassor caiu e seu tridente se partiu! Os Nerídios voltam a nadar livres pelos recifes de Nerídia.",
	},
	"verdania": {
		"nome": "Verdânia", "subtitulo": "Cânion das Árvores Gigantes", "tipo": "selva",
		"comprimento": 4600.0, "velocidade": 46.0, "chefe": "VESPA-RAINHA COLOSSAL", "volta_para": "verdania",
		"imperador": "Imperatriz da Colmeia, soberana de Verdânia",
		"fala": "\"A FLORESTA INTEIRA SERVE À COLMEIA! NINGUÉM ESCAPA!\"",
		"povo": "Verdanos",
		"missao": "A Vespa-Rainha Colossal tomou o trono de Verdânia com a ajuda dos robôs mineradores. Os Verdanos, guardiões da floresta, estão presos em jaulas de ferro ao longo do rio. Abra as jaulas a tiros e derrube a imperatriz!",
		"libertacao": "A Imperatriz da Colmeia foi derrotada! Os Verdanos retomam a floresta e as minas dos robôs se calam.",
	},
	"rota_cinturao": {
		"nome": "Cinturão de Ferro", "subtitulo": "Rota Nerídia → Verdânia", "tipo": "espaco",
		"variante": "asteroides", "destino": "verdania",
		"comprimento": 3800.0, "velocidade": 55.0, "chefe": "FRAGATA CORSÁRIA", "volta_para": "verdania",
		"imperador": "Nau capitânia dos piratas a serviço de Ferrum",
		"fala": "\"NINGUÉM ATRAVESSA O CINTURÃO SEM PAGAR PEDÁGIO!\"",
		"missao": "Piratas a serviço da Legião Ferrum bloqueiam o Cinturão de Ferro, a única passagem até Verdânia. Abra caminho entre os asteroides e cuidado com os buracos negros: pegue os Estabilizadores Gravitacionais!",
		"libertacao": "Rota aberta! E nos destroços da fragata você encontrou a ÂNCORA GRAVITACIONAL.",
	},
	"rota_nebulosa": {
		"nome": "Nebulosa Carmesim", "subtitulo": "Rota Verdânia → Ferrum", "tipo": "espaco",
		"variante": "nebulosa", "destino": "ferrum",
		"comprimento": 4000.0, "velocidade": 55.0, "chefe": "OLHO DA NEBULOSA", "volta_para": "ferrum",
		"imperador": "Sentinela de cristal que vigia a fronteira de Ferrum",
		"fala": "\"INTRUSO DETECTADO. FRONTEIRA DE FERRUM. ELIMINAR.\"",
		"missao": "Do outro lado da Nebulosa Carmesim fica Ferrum, o mundo-fábrica de onde vem toda a Legião. A fronteira é vigiada por cristais vivos e por um aglomerado de buracos negros. Atravesse e chegue ao Planeta dos Robôs!",
		"libertacao": "A sentinela foi destruída. Ferrum, o Planeta dos Robôs, está à vista.",
	},
	"ferrum": {
		"nome": "Ferrum", "subtitulo": "Cidade do Grande Soldador", "tipo": "cidade",
		"comprimento": 4800.0, "velocidade": 48.0, "chefe": "O GRANDE SOLDADOR", "volta_para": "ferrum",
		"imperador": "Imperador de Ferrum e comandante da Legião",
		"fala": "\"EU FORJEI CADA ROBÔ DESTA GALÁXIA. VOU FORJAR SUA DERROTA!\"",
		"povo": "robôs operários",
		"missao": "Ferrum é governado pelo Grande Soldador, o imperador que constrói a Legião. Os robôs operários foram reprogramados à força e trancados em cápsulas de controle. Voe ao lado da cidade-fábrica, destrua as cápsulas para libertá-los e enfrente o imperador na Grande Forja!",
		"libertacao": "O Grande Soldador foi derrotado! Os robôs operários de Ferrum estão livres e as forjas da Legião se apagam.",
	},
}

## Inimigos. comp = comportamento padrão; tiro = segundos entre disparos (0 = não atira).
const INIMIGOS := {
	# Nerídia (oceano)
	"peixe": {"hp": 3.0, "pontos": 100, "raio": 1.9, "tiro": 2.8, "comp": "onda", "vel": 16.0},
	"agua_viva": {"hp": 9.0, "pontos": 250, "raio": 2.4, "tiro": 2.0, "comp": "deriva", "vel": 0.0},
	"mina": {"hp": 2.0, "pontos": 60, "raio": 1.8, "tiro": 0.0, "comp": "mina", "vel": 0.0},
	"tubarao": {"hp": 7.0, "pontos": 300, "raio": 2.4, "tiro": 0.0, "comp": "kamikaze", "vel": 34.0},
	"torre_coral": {"hp": 6.0, "pontos": 200, "raio": 2.4, "tiro": 1.7, "comp": "torre", "vel": 0.0},
	# Verdânia (selva)
	"vespa": {"hp": 2.0, "pontos": 90, "raio": 1.7, "tiro": 3.2, "comp": "onda", "vel": 20.0},
	"libelula": {"hp": 6.0, "pontos": 220, "raio": 2.1, "tiro": 1.4, "comp": "escolta", "vel": 0.0},
	"besouro": {"hp": 10.0, "pontos": 320, "raio": 2.6, "tiro": 0.0, "comp": "kamikaze", "vel": 26.0},
	"planta": {"hp": 7.0, "pontos": 200, "raio": 2.6, "tiro": 1.5, "comp": "torre", "vel": 0.0},
	"esporo": {"hp": 2.0, "pontos": 60, "raio": 1.8, "tiro": 0.0, "comp": "mina", "vel": 0.0},
	# Robôs (exército invasor de Verdânia e das rotas)
	"robo": {"hp": 14.0, "pontos": 400, "raio": 3.0, "tiro": 1.6, "comp": "andador", "vel": 7.0},
	"sentinela": {"hp": 5.0, "pontos": 180, "raio": 2.0, "tiro": 1.9, "comp": "escolta", "vel": 0.0},
	# Rotas espaciais
	"caca": {"hp": 5.0, "pontos": 200, "raio": 2.1, "tiro": 1.3, "comp": "escolta", "vel": 0.0},
	"drone": {"hp": 2.0, "pontos": 80, "raio": 1.7, "tiro": 3.0, "comp": "onda", "vel": 22.0},
	"mina_espacial": {"hp": 2.0, "pontos": 60, "raio": 1.8, "tiro": 0.0, "comp": "mina", "vel": 0.0},
	"cristal": {"hp": 8.0, "pontos": 240, "raio": 2.3, "tiro": 2.0, "comp": "deriva", "vel": 0.0},
	# Ferrum (planeta dos robôs)
	"torreta": {"hp": 8.0, "pontos": 250, "raio": 2.4, "tiro": 1.5, "comp": "torre", "vel": 0.0},
	"soldadinho": {"hp": 3.0, "pontos": 120, "raio": 1.8, "tiro": 2.4, "comp": "onda", "vel": 21.0},
}


static func criar_fase(id: String, do_checkpoint: bool) -> FaseBase:
	var f: FaseBase
	match str(FASES[id]["tipo"]):
		"oceano":
			f = FaseOceano.new()
		"selva":
			f = FaseSelva.new()
		"cidade":
			f = FaseCidade.new()
		_:
			f = FaseEspaco.new()
	f.id_fase = id
	f.usar_checkpoint = do_checkpoint
	return f


static func requisito(id: String) -> String:
	if PLANETAS.has(id):
		return str(PLANETAS[id]["requisito"])
	if ROTAS.has(id):
		return str(ROTAS[id]["requisito"])
	return ""


static func nome_de(id: String) -> String:
	if PLANETAS.has(id):
		return str(PLANETAS[id]["nome"])
	if ROTAS.has(id):
		return str(ROTAS[id]["nome"])
	return id


## Próximo objetivo sugerido (primeiro conteúdo liberado e ainda não concluído).
static func proximo_objetivo() -> String:
	var ordem := ["neridia", "rota_cinturao", "verdania", "rota_nebulosa", "ferrum", "rota_cinzas", "ignea"]
	for id in ordem:
		if not Game.concluido(id) and Game.desbloqueado(id):
			return id
	return "rota_cinzas"
