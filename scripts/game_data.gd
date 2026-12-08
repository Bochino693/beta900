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
		"pos": Vector3(0, 0, -3000), "raio": 300.0,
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
		"pos": Vector3(-3000, 300, -5000), "raio": 340.0,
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
		"pos": Vector3(-4600, -250, -8200), "raio": 310.0,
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
		"descricao": "Rios de lava, vulcões em erupção e tempestades de cinzas.",
		"pos": Vector3(-2600, 350, -11400), "raio": 260.0,
		"requisito": "rota_cinzas", "fase": "ignea", "em_breve": false,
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
		"descricao": "Cavernas de gelo eterno, cachoeiras congeladas e nevascas.",
		"pos": Vector3(900, 500, -12600), "raio": 280.0,
		"requisito": "rota_glacial", "fase": "glacialis", "em_breve": false,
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
		"descricao": "Dunas cor de ferrugem e as ruínas de uma civilização antiga.",
		"pos": Vector3(3600, -300, -10200), "raio": 320.0,
		"requisito": "rota_deserto", "fase": "arenaria", "em_breve": false,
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
		"descricao": "Um mundo inteiro de cristais que cantam. O coração da Legião.",
		"pos": Vector3(4800, 600, -6600), "raio": 380.0,
		"requisito": "rota_cristal", "fase": "cristalis", "em_breve": false,
		"visual": {
			"agua_funda": Color(0.15, 0.02, 0.3), "agua_rasa": Color(0.5, 0.2, 0.8),
			"praia": Color(0.4, 0.9, 0.9), "terra_a": Color(0.2, 0.6, 0.7), "terra_b": Color(0.6, 0.3, 0.8),
			"topo": Color(0.95, 0.85, 1.0), "atmosfera": Color(0.8, 0.5, 1.0),
			"nivel_mar": 0.5, "escala": 3.4, "gelo": 0.0, "lava": 0.0, "semente": Vector3(5.5, 5.5, 9.9),
			"nuvens": 0.2, "cor_nuvem": Color(0.9, 0.8, 1.0), "aneis": true, "cor_anel": Color(0.7, 0.6, 1.0),
		},
	},
	# Ato III: o Mundo-Trono fica na Galáxia X, do outro lado do Portal Antigo
	# ("galaxia_x": o mapa não desenha um planeta; mostra o farol de Zênite atrás da fenda)
	"zenite": {
		"nome": "Zênite", "titulo": "O Mundo-Trono",
		"descricao": "A capital dos Imperadores Supremos, no coração da Galáxia X.",
		"pos": Vector3(5566, 736, -8201), "raio": 60.0, "galaxia_x": true,
		"requisito": "rota_portal", "fase": "zenite", "em_breve": false,
		"visual": {
			"agua_funda": Color(0.05, 0.02, 0.02), "agua_rasa": Color(0.4, 0.25, 0.08),
			"praia": Color(0.1, 0.08, 0.06), "terra_a": Color(0.06, 0.05, 0.05), "terra_b": Color(0.12, 0.1, 0.08),
			"topo": Color(0.9, 0.7, 0.3), "atmosfera": Color(1.0, 0.6, 0.3),
			"nivel_mar": 0.3, "escala": 3.0, "gelo": 0.0, "lava": 0.0, "semente": Vector3(8.8, 2.2, 4.4),
			"nuvens": 0.2, "cor_nuvem": Color(1.0, 0.8, 0.5), "aneis": true, "cor_anel": Color(1.0, 0.75, 0.35),
		},
	},
}

## Ordem da campanha.
const ORDEM := ["neridia", "rota_cinturao", "verdania", "rota_nebulosa", "ferrum", "rota_cinzas", "ignea",
	"rota_glacial", "glacialis", "rota_deserto", "arenaria", "rota_cristal", "cristalis",
	"rota_portal", "zenite"]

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
		"requisito": "ferrum", "fase": "rota_cinzas", "em_breve": false,
	},
	"rota_glacial": {
		"nome": "Corredor Gelado", "de": "ignea", "para": "glacialis",
		"requisito": "ignea", "fase": "rota_glacial", "em_breve": false,
	},
	"rota_deserto": {
		"nome": "Tempestade Solar", "de": "glacialis", "para": "arenaria",
		"requisito": "glacialis", "fase": "rota_deserto", "em_breve": false,
	},
	"rota_cristal": {
		"nome": "Fenda Prismática", "de": "arenaria", "para": "cristalis",
		"requisito": "arenaria", "fase": "rota_cristal", "em_breve": false,
	},
	# Ato III: o portal desta rota é a fenda antiga além de Cristalis (navegacao.gd)
	"rota_portal": {
		"nome": "Portal Antigo", "de": "cristalis", "para": "zenite",
		"requisito": "cristalis", "fase": "rota_portal", "em_breve": false,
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
		"missao": "Primeira missão da TEG: Talassor, um titã que se coroou Rei dos Mares, tomou Nerídia com seu tridente e aprisionou o povo-coral, os Nerídios, em bolhas-prisão espalhadas pelo cânion. Estoure as bolhas para libertá-los e enfrente o tirano no fundo do abismo!",
		"libertacao": "Talassor caiu e seu tridente se partiu! Os Nerídios voltam a nadar livres pelos recifes de Nerídia.",
	},
	"verdania": {
		"nome": "Verdânia", "subtitulo": "Cânion das Árvores Gigantes", "tipo": "selva",
		"comprimento": 4600.0, "velocidade": 46.0, "chefe": "VESPA-RAINHA COLOSSAL", "volta_para": "verdania",
		"imperador": "Imperatriz da Colmeia, soberana de Verdânia",
		"fala": "\"A FLORESTA INTEIRA SERVE À COLMEIA! NINGUÉM ESCAPA!\"",
		"povo": "Verdanos",
		"missao": "A TEG recebeu um pedido de socorro de Verdânia: a Vespa-Rainha Colossal tomou o trono com a ajuda dos robôs mineradores, e os Verdanos, guardiões da floresta, estão presos em jaulas de ferro ao longo do rio. Abra as jaulas a tiros e derrube a imperatriz!",
		"libertacao": "A Imperatriz da Colmeia foi derrotada! Os Verdanos retomam a floresta e as minas dos robôs se calam.",
	},
	"rota_cinturao": {
		"nome": "Cinturão de Ferro", "subtitulo": "Rota Nerídia → Verdânia", "tipo": "espaco",
		"variante": "asteroides", "destino": "verdania",
		"comprimento": 3800.0, "velocidade": 55.0, "chefe": "FRAGATA CORSÁRIA", "volta_para": "verdania",
		"imperador": "Nau capitânia dos piratas a serviço de Ferrum",
		"fala": "\"NINGUÉM ATRAVESSA O CINTURÃO SEM PAGAR PEDÁGIO!\"",
		"missao": "Piratas a serviço da Legião Ferrum bloqueiam o Cinturão de Ferro, a rota dos cargueiros da TEG até Verdânia. Abra caminho entre os asteroides e cuidado com os buracos negros: pegue os Estabilizadores Gravitacionais!",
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
		"fala": "\"EU FORJEI CADA ROBÔ DESTA GALÁXIA. E QUEM ME DEU O FOGO JÁ ESTÁ A CAMINHO!\"",
		"povo": "robôs operários",
		"missao": "Ferrum é governado pelo Grande Soldador, o imperador que constrói a Legião. Os robôs operários foram reprogramados à força e trancados em cápsulas de controle. Para o Comando da TEG, esta é a última missão: com o Soldador derrotado, a crise de Ártemis termina. Destrua as cápsulas e enfrente o imperador na Grande Forja!",
		"libertacao": "O Grande Soldador foi derrotado! Os robôs operários de Ferrum estão livres e as forjas da Legião se apagam. Na Estação Aurora, a TEG prepara a festa da vitória.",
	},
	"rota_cinzas": {
		"nome": "Corredor das Cinzas", "subtitulo": "Rota Ferrum → Ígnea", "tipo": "rota_cinzas",
		"variante": "cinzas", "destino": "ignea",
		"comprimento": 4000.0, "velocidade": 56.0, "chefe": "ENCOURAÇADO FORNALHA", "volta_para": "ignea",
		"imperador": "Nau-forja da Armada Suprema que guarda o caminho para Ígnea",
		"fala": "\"A ARMADA NÃO RECUA. A ARMADA NÃO ESQUECE.\"",
		"missao": "Depois da queda da Estação Aurora, a Armada Suprema tomou os estaleiros da Legião no Corredor das Cinzas. Entre nuvens de fuligem e meteoros em chamas, esquadras da TEG lutam para abrir caminho até Ígnea. Um encouraçado-forja vigia a passagem: atravesse a batalha e afunde a nau!",
		"libertacao": "O Encouraçado Fornalha afundou nas cinzas. Ígnea, o Planeta Vulcânico, está à frente.",
	},
	"ignea": {
		"nome": "Ígnea", "subtitulo": "Rios de Fogo", "tipo": "vulcao",
		"comprimento": 4700.0, "velocidade": 47.0, "chefe": "IGNAR, O SENHOR DAS BRASAS", "volta_para": "ignea",
		"imperador": "Vassalo dos Imperadores Supremos, senhor das fornalhas de Ígnea",
		"fala": "\"ESTE MUNDO QUEIMA SOB O MEU COMANDO! VIRE CINZA!\"",
		"povo": "Ígneos",
		"missao": "Ignar, um colosso de magma vestido com armadura de obsidiana, é o vassalo dos Imperadores Supremos em Ígnea, e a Armada desceu para protegê-lo: no céu de cinzas, caças da TEG e da Armada se enfrentam. Os Ígneos, o povo-salamandra, estão acorrentados em jaulas de obsidiana sobre os rios de lava. Quebre as jaulas e apague o Senhor das Brasas!",
		"libertacao": "Ignar desmoronou em rocha fria! Os Ígneos estão livres, as fornalhas se apagaram e a Armada recuou de Ígnea. A primeira vitória da guerra.",
	},
	"rota_glacial": {
		"nome": "Corredor Gelado", "subtitulo": "Rota Ígnea → Glacialis", "tipo": "rota_glacial",
		"variante": "gelo", "destino": "glacialis",
		"comprimento": 4000.0, "velocidade": 56.0, "chefe": "COMETA-FORTALEZA", "volta_para": "glacialis",
		"imperador": "Fortaleza da Armada Suprema escavada no núcleo de um cometa",
		"fala": "\"BEM-VINDO AO FRIO DO ESPAÇO. AQUI NADA SOBREVIVE.\"",
		"missao": "O Corredor Gelado é um rio de cometas e estilhaços de gelo. A Armada Suprema escavou uma fortaleza no maior deles para fechar o caminho até Glacialis, onde a TEG perdeu contato com duas esquadras. Desvie dos cometas e derrube a fortaleza!",
		"libertacao": "O Cometa-Fortaleza se partiu em mil cristais. Glacialis, o Planeta de Gelo, brilha à frente.",
	},
	"glacialis": {
		"nome": "Glacialis", "subtitulo": "Cavernas do Gelo Eterno", "tipo": "gelo",
		"comprimento": 4700.0, "velocidade": 46.0, "chefe": "BÓREA, A SERPENTE DO INVERNO", "volta_para": "glacialis",
		"imperador": "Imperatriz do Gelo Eterno, tirana de Glacialis",
		"fala": "\"O INVERNO É ETERNO. E VOCÊ VAI CONGELAR COM ELE!\"",
		"povo": "Glaciais",
		"missao": "Bórea, uma serpente colossal de gelo coroada pelos Imperadores Supremos, congelou o planeta e prendeu os Glaciais em blocos de gelo nas cavernas. Os sobreviventes da TEG resistem na nevasca. Quebre os blocos a tiros e enfrente a serpente no coração da tempestade!",
		"libertacao": "Bórea se partiu como vidro! O degelo começou e os Glaciais cantam de novo nas cavernas.",
	},
	"rota_deserto": {
		"nome": "Tempestade Solar", "subtitulo": "Rota Glacialis → Arenária", "tipo": "rota_solar",
		"variante": "solar", "destino": "arenaria",
		"comprimento": 4000.0, "velocidade": 57.0, "chefe": "ARRAIA DE PLASMA", "volta_para": "arenaria",
		"imperador": "Criatura de plasma domada pela Armada para guardar a tempestade",
		"fala": "\"...ZZZRRRAAAHHH!\"",
		"missao": "A estrela Ártemis está em fúria: labaredas solares varrem a rota até Arenária, onde a TEG localizou um campo de prisioneiros. No meio da tempestade nada uma Arraia de Plasma domada pela Armada. Fuja das labaredas e vença a criatura!",
		"libertacao": "A Arraia de Plasma se desfez em luz. A tempestade passou: Arenária está à vista.",
	},
	"arenaria": {
		"nome": "Arenária", "subtitulo": "Ruínas da Areia Rubra", "tipo": "deserto",
		"comprimento": 4700.0, "velocidade": 48.0, "chefe": "KHEPRAX, O ESCARAVELHO-REI", "volta_para": "arenaria",
		"imperador": "Faraó de bronze, tirano de Arenária",
		"fala": "\"AS AREIAS ENTERRAM TODOS OS REIS. MENOS EU!\"",
		"povo": "Arenitas",
		"missao": "Kheprax, um escaravelho colossal de bronze e ouro, declarou-se faraó de Arenária e escava as ruínas antigas atrás de um poder esquecido. Os Arenitas estão presos em sarcófagos ao longo do cânion. Liberte-os e derrube o Escaravelho-Rei!",
		"libertacao": "Kheprax caiu sobre as próprias ruínas! Os Arenitas estão livres — e entre os prisioneiros estava a Dra. Lira Soren, cientista da TEG desaparecida desde o ataque à Aurora. Nas ruínas, ela decifrou um mapa que aponta para Cristalis... e para muito além.",
		"revelacao": ["DRA. LIRA SOREN — CIÊNCIA DA TEG", "{NOME}, escute com atenção: decifrei as ruínas. Os Imperadores Supremos não governam só Ártemis. Da GALÁXIA X, eles escolhem um tirano para cada mundo do universo e obrigam os planetas a viver em ditadura — e quando um povo se liberta, mandam a Armada. Cada tirano que você derrubou era só um capataz deles. Mas existe um caminho até o trono: um portal antigo, escondido em Cristalis. E mais: os registros da Armada falam de prisioneiros da TEG levados pela fenda. {ALA} está entre eles."],
	},
	"rota_cristal": {
		"nome": "Fenda Prismática", "subtitulo": "Rota Arenária → Cristalis", "tipo": "rota_prisma",
		"variante": "prisma", "destino": "cristalis",
		"comprimento": 4200.0, "velocidade": 57.0, "chefe": "HIDRA DE CRISTAL", "volta_para": "cristalis",
		"imperador": "Guardiã de três cabeças da Fenda Prismática",
		"fala": "\"TRÊS VOZES. UM SÓ CANTO. O SEU FIM.\"",
		"missao": "A Fenda Prismática é uma rachadura no espaço onde a luz se parte em mil cores. Do outro lado está Cristalis, o coração da Legião. Uma hidra de cristal guarda a fenda. Atravesse os prismas e quebre suas três cabeças!",
		"libertacao": "A Hidra de Cristal se estilhaçou. O caminho para Cristalis está aberto.",
		"revelacao": ["DRA. LIRA SOREN — CIÊNCIA DA TEG", "Esta fenda é uma das janelas que os Imperadores Supremos usam para vigiar Ártemis. Do outro lado de Cristalis existe um portal antigo — a única passagem até a Galáxia X. Se o Arquiteto cair, o portal se abre."],
	},
	"cristalis": {
		"nome": "Cristalis", "subtitulo": "O Coração de Cristal", "tipo": "cristal",
		"comprimento": 5200.0, "velocidade": 48.0, "chefe": "O ARQUITETO", "volta_para": "cristalis",
		"imperador": "Vice-rei dos Imperadores Supremos em Ártemis",
		"fala": "\"EU SIRVO AOS IMPERADORES SUPREMOS. NENHUM MUNDO É LIVRE. NEM O SEU.\"",
		"povo": "Cristalinos",
		"missao": "O Grande Soldador nunca foi o verdadeiro mestre: a Legião foi projetada pelo Arquiteto, a mente de cristal que governa Ártemis em nome dos Imperadores Supremos da Galáxia X. Ele silenciou os Cristalinos para usar o canto dos cristais como energia. Liberte o último povo, destrua o Arquiteto e abra o portal para a Galáxia X!",
		"revelacao": ["DRA. LIRA SOREN — CIÊNCIA DA TEG", "O Arquiteto é o vice-rei dos Imperadores Supremos. Ele não governa Ártemis: ele a administra para eles. Destrua-o e o portal para a Galáxia X vai se abrir. Lá acaba a ditadura — em todos os mundos do universo."],
		"libertacao": "O Arquiteto se estilhaçou e os cristais voltaram a cantar. Ártemis está livre — e no coração de Cristalis o portal se abriu. A Galáxia X espera. Os Imperadores Supremos agora sabem o seu nome, Tenente {NOME}. E do outro lado, {ALA} espera por você.",
	},
	# --- Ato III: a Galáxia X -------------------------------------------------
	"rota_portal": {
		"nome": "Portal Antigo", "subtitulo": "Rota Cristalis → Galáxia X", "tipo": "portal",
		"variante": "portal", "destino": "zenite",
		"comprimento": 4400.0, "velocidade": 58.0, "chefe": "O ARAUTO SUPREMO", "volta_para": "zenite",
		"imperador": "Encouraçado-guardião do Portal Antigo, a voz dos Imperadores Supremos",
		"fala": "\"CURVA-TE, PEQUENA CHAMA. NINGUÉM ATRAVESSA O PORTAL SEM SER ANUNCIADO AOS SOBERANOS.\"",
		"missao": "Tenente {NOME}, o portal está aberto e a TEG inteira vai com você: a Esperança e todas as esquadras que ainda voam. Do outro lado do túnel de dobra fica a Galáxia X — e, em algum lugar dela, {ALA}. A Armada Suprema vai tentar fechar a passagem. Mantenha a formação, proteja a Esperança e não pare até ver o céu da Galáxia X!",
		"revelacao": ["DRA. LIRA SOREN — CIÊNCIA DA TEG", "{NOME}, os sensores da Esperança captaram um sinal da TEG do outro lado do portal: é o transponder de {ALA}! Fraco, mas [vivo|viva]. Vem de Zênite, o Mundo-Trono dos Imperadores Supremos."],
		"libertacao": "O Arauto Supremo caiu às portas da Galáxia X e a frota da TEG atravessou o Portal Antigo. Diante de vocês brilha o núcleo da Galáxia X — e, sob ele, Zênite, o Mundo-Trono, onde {ALA} está pres[o|a].",
	},
	"zenite": {
		"nome": "Zênite", "subtitulo": "Cidadela Suprema", "tipo": "zenite",
		"comprimento": 5400.0, "velocidade": 48.0, "chefe": "OS IMPERADORES SUPREMOS", "volta_para": "zenite",
		"imperador": "Xerion, Kravos e Nyxara no Trono Supremo — senhores da Galáxia X",
		"fala": "\"AJOELHA-TE DIANTE DO TRONO, {NOME}. TODOS OS MUNDOS DO UNIVERSO NOS PERTENCEM — E O TEU SERÁ O PRÓXIMO.\"",
		"povo": "prisioneiros",
		"missao": "Zênite, o Mundo-Trono: uma cidade do tamanho de um planeta, erguida em ônix e ouro para os Imperadores Supremos. Nas prisões da Cidadela estão povos de todos os mundos de Ártemis — e, no centro dela, a prisão de {ALA}. Voe rasante pelas avenidas, derrube as baterias antiaéreas, abra as prisões e liberte [o|a] Tenente {ALA}. Depois, juntos, subam até o Trono Supremo. Esta é a última batalha, {NOME}.",
		"libertacao": "O Trono Supremo desabou sobre Zênite e a Coroa se apagou. Os Imperadores Supremos caíram — e, com eles, a ditadura em todos os mundos do universo. Os povos de Ártemis estão livres. E {ALA} volta para casa voando ao seu lado.",
	},
}

## Inimigos. comp = comportamento padrão; tiro = segundos entre disparos (0 = não atira).
const INIMIGOS := {
	# Modo Arcade (alvos: não atiram)
	"alvo": {"hp": 1.0, "pontos": 100, "raio": 2.3, "tiro": 0.0, "comp": "alvo", "vel": 0.0},
	"alvo_veloz": {"hp": 1.0, "pontos": 250, "raio": 2.3, "tiro": 0.0, "comp": "cruzar", "vel": 0.0},
	"alvo_blindado": {"hp": 5.0, "pontos": 500, "raio": 2.8, "tiro": 0.0, "comp": "alvo", "vel": 0.0},
	"alvo_ouro": {"hp": 1.0, "pontos": 1000, "raio": 2.3, "tiro": 0.0, "comp": "cruzar", "vel": 0.0},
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
	# Ígnea (vulcânico)
	"mariposa_brasa": {"hp": 3.0, "pontos": 110, "raio": 1.8, "tiro": 3.0, "comp": "onda", "vel": 19.0},
	"salamandra": {"hp": 7.0, "pontos": 300, "raio": 2.3, "tiro": 0.0, "comp": "kamikaze", "vel": 32.0},
	"golem_magma": {"hp": 16.0, "pontos": 450, "raio": 3.0, "tiro": 1.8, "comp": "andador", "vel": 6.0},
	"geiser": {"hp": 7.0, "pontos": 220, "raio": 2.5, "tiro": 1.6, "comp": "torre", "vel": 0.0},
	"bolha_lava": {"hp": 2.0, "pontos": 60, "raio": 1.8, "tiro": 0.0, "comp": "mina", "vel": 0.0},
	# Glacialis (gelo)
	"morcego_gelo": {"hp": 3.0, "pontos": 110, "raio": 1.8, "tiro": 3.0, "comp": "onda", "vel": 21.0},
	"serpe_gelo": {"hp": 7.0, "pontos": 300, "raio": 2.3, "tiro": 0.0, "comp": "kamikaze", "vel": 30.0},
	"golem_gelo": {"hp": 16.0, "pontos": 450, "raio": 3.0, "tiro": 1.8, "comp": "andador", "vel": 6.0},
	"torre_gelo": {"hp": 7.0, "pontos": 220, "raio": 2.5, "tiro": 1.5, "comp": "torre", "vel": 0.0},
	"estilhaco_gelo": {"hp": 2.0, "pontos": 60, "raio": 1.8, "tiro": 0.0, "comp": "mina", "vel": 0.0},
	# Arenária (deserto)
	"escaravelho": {"hp": 6.0, "pontos": 230, "raio": 2.1, "tiro": 1.4, "comp": "escolta", "vel": 0.0},
	"verme_areia": {"hp": 9.0, "pontos": 320, "raio": 2.6, "tiro": 0.0, "comp": "kamikaze", "vel": 28.0},
	"abutre": {"hp": 3.0, "pontos": 110, "raio": 1.9, "tiro": 3.0, "comp": "onda", "vel": 20.0},
	"obelisco": {"hp": 8.0, "pontos": 250, "raio": 2.5, "tiro": 1.5, "comp": "torre", "vel": 0.0},
	"mina_areia": {"hp": 2.0, "pontos": 60, "raio": 1.8, "tiro": 0.0, "comp": "mina", "vel": 0.0},
	# Cristalis (cristal)
	"prisma": {"hp": 8.0, "pontos": 260, "raio": 2.3, "tiro": 1.8, "comp": "deriva", "vel": 0.0},
	"eco": {"hp": 3.0, "pontos": 120, "raio": 1.8, "tiro": 2.8, "comp": "onda", "vel": 22.0},
	"guardiao_cristal": {"hp": 18.0, "pontos": 500, "raio": 3.0, "tiro": 1.7, "comp": "andador", "vel": 6.0},
	"fragmento": {"hp": 2.0, "pontos": 60, "raio": 1.8, "tiro": 0.0, "comp": "mina", "vel": 0.0},
	"lanca_cristal": {"hp": 7.0, "pontos": 280, "raio": 2.2, "tiro": 0.0, "comp": "kamikaze", "vel": 34.0},
	# Rotas novas
	"meteoro": {"hp": 4.0, "pontos": 90, "raio": 2.4, "tiro": 0.0, "comp": "kamikaze", "vel": 30.0},
	"cometa": {"hp": 4.0, "pontos": 90, "raio": 2.4, "tiro": 0.0, "comp": "kamikaze", "vel": 30.0},
	"chama_solar": {"hp": 3.0, "pontos": 120, "raio": 2.0, "tiro": 2.6, "comp": "onda", "vel": 22.0},
	# Galáxia X (Ato III): guarda imperial dos Imperadores Supremos
	"guarda_imperial": {"hp": 8.0, "pontos": 320, "raio": 2.4, "tiro": 1.25, "comp": "escolta", "vel": 0.0},
	"sentinela_imperial": {"hp": 3.0, "pontos": 130, "raio": 2.0, "tiro": 2.6, "comp": "onda", "vel": 22.0},
	"torreta_imperial": {"hp": 9.0, "pontos": 280, "raio": 2.7, "tiro": 1.4, "comp": "torre", "vel": 0.0},
	"lanca_imperial": {"hp": 5.0, "pontos": 260, "raio": 2.0, "tiro": 0.0, "comp": "kamikaze", "vel": 36.0},
	"armada_caca": {"hp": 4.0, "pontos": 220, "raio": 2.3, "tiro": 1.6, "comp": "escolta", "vel": 0.0},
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
		"espaco":
			f = FaseEspaco.new()
		_:
			# planetas e rotas novos: scripts/fase_<tipo>.gd (ex.: fase_vulcao.gd, fase_rota_cinzas.gd)
			var caminho := "res://scripts/fase_%s.gd" % str(FASES[id]["tipo"])
			if ResourceLoader.exists(caminho):
				f = load(caminho).new()
			else:
				f = FaseEspaco.new()
	f.id_fase = id
	f.usar_checkpoint = do_checkpoint
	return f


## Uma fase "em breve" é a que ainda não tem script jogável.
static func em_breve(id: String) -> bool:
	var d: Dictionary = PLANETAS[id] if PLANETAS.has(id) else ROTAS.get(id, {})
	if d.is_empty() or bool(d.get("em_breve", false)):
		return true
	var f := str(d.get("fase", ""))
	if f == "" or not FASES.has(f):
		return true
	var tipo := str(FASES[f]["tipo"])
	if tipo in ["oceano", "selva", "cidade", "espaco"]:
		return false
	return not ResourceLoader.exists("res://scripts/fase_%s.gd" % tipo)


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
	for id in ORDEM:
		if not Game.concluido(id) and Game.desbloqueado(id) and not em_breve(id):
			return id
	for id in ORDEM:
		if not Game.concluido(id) and Game.desbloqueado(id):
			return id
	return "cristalis"
