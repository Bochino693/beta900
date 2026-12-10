class_name Inventario
## =============================================================================
##  ECONOMIA, INVENTÁRIO E FABRICAÇÃO da X-1.
##
##  Nas fases do Modo História os inimigos abatidos deixam chips de estelares
##  (✦, a moeda do jogo) e fragmentos do mundo; as cápsulas-prisão e os chefes também. No
##  hangar o jogador fabrica peças novas (armas, escudos, propulsores, cascos,
##  módulos), pinturas e cores de propulsor, e equipa a nave.
##
##  Estado salvo em Game.progresso["inventario"]:
##    {"estelares": int, "fragmentos": {id: n}, "itens": [ids], "equipado": {slot: id},
##     "pintura": id, "motor_cor": id, "pinturas": [ids], "motores": [ids]}
##
##  Só funções e constantes estáticas. Uso nas fases:
##    Inventario.soltar_saque(fase, pos, pontos)   inimigo abatido
##    Inventario.saque_capsula(fase, pos)          cápsula-prisão aberta
##    Inventario.saque_chefe(fase)                 chefe derrotado
##    Inventario.resumo_fase(fase)                 o que foi coletado na fase
##  Na nave:  Inventario.config_nave()  e  Inventario.pintar(modelo)
## =============================================================================

const SLOTS := ["arma", "escudo", "motor", "casco", "modulo", "nave"]
const NOMES_SLOT := {
	"arma": "ARMA PRINCIPAL", "escudo": "GERADOR DE ESCUDO", "motor": "PROPULSOR",
	"casco": "BLINDAGEM DO CASCO", "modulo": "MÓDULO AUXILIAR", "nave": "NAVE",
}
const PADRAO := {"arma": "laser_padrao", "escudo": "escudo_mk1", "motor": "motor_padrao", "casco": "casco_padrao", "modulo": "",
	"nave": "nave_x1"}
const PINTURA_PADRAO := "teg_padrao"
const MOTOR_PADRAO := "motor_azul"

# -----------------------------------------------------------------------------
#  FRAGMENTOS (materiais de fabricação). "forma": cristal, lasca ou nucleo.
# -----------------------------------------------------------------------------
const FRAGMENTOS := {
	"sucata": {"nome": "Sucata Estelar", "cor": Color(0.68, 0.72, 0.78), "forma": "lasca", "raridade": "comum",
		"desc": "Ligas e circuitos arrancados de naves abatidas. Moeda de troca de todo mecânico da TEG."},
	"perola": {"nome": "Pérola Abissal", "cor": Color(0.3, 0.85, 1.0), "forma": "cristal", "raridade": "mundo",
		"desc": "Cristal de pressão formado no fundo dos abismos de Nerídia. Conduz energia quase sem perdas."},
	"ambar": {"nome": "Âmbar Vivo", "cor": Color(1.0, 0.6, 0.12), "forma": "cristal", "raridade": "mundo",
		"desc": "Resina fóssil que ainda pulsa. Os Verdanos selam feridas com ela — e a TEG, cascos."},
	"poeira": {"nome": "Poeira de Nebulosa", "cor": Color(1.0, 0.27, 0.42), "forma": "cristal", "raridade": "mundo",
		"desc": "Gás ionizado condensado da Nebulosa Carmesim. Instável, mas alimenta propulsores iônicos."},
	"liga": {"nome": "Liga de Ferrum", "cor": Color(0.92, 0.58, 0.3), "forma": "lasca", "raridade": "mundo",
		"desc": "Aço de forja da Legião, temperado nas fornalhas do Grande Soldador."},
	"brasa": {"nome": "Brasa Ígnea", "cor": Color(1.0, 0.34, 0.06), "forma": "cristal", "raridade": "mundo",
		"desc": "Magma que nunca esfria. Guarda calor suficiente para empurrar uma fragata."},
	"gelo": {"nome": "Gelo Eterno", "cor": Color(0.7, 0.93, 1.0), "forma": "cristal", "raridade": "mundo",
		"desc": "Gelo que não derrete a nenhuma temperatura conhecida. Absorve impactos como nenhuma liga."},
	"vidro": {"nome": "Vidro Solar", "cor": Color(1.0, 0.8, 0.3), "forma": "cristal", "raridade": "mundo",
		"desc": "Areia de Arenária fundida pelas labaredas de Ártemis. Converte luz em energia."},
	"prisma": {"nome": "Prisma Cantante", "cor": Color(0.86, 0.5, 1.0), "forma": "cristal", "raridade": "mundo",
		"desc": "Cristal vivo de Cristalis. Vibra numa frequência que afina qualquer feixe."},
	"armada": {"nome": "Tecnologia da Armada", "cor": Color(0.66, 0.3, 1.0), "forma": "lasca", "raridade": "mundo",
		"desc": "Componentes de obsidiana e ouro das naves da Armada Suprema. Engenharia que a TEG ainda não domina."},
	"nucleo": {"nome": "Núcleo de Tirano", "cor": Color(1.0, 0.14, 0.2), "forma": "nucleo", "raridade": "raro",
		"desc": "Coração energético arrancado de um tirano derrotado. Raríssimo e perigoso."},
	# relíquias: uma por chefe, só na primeira vitória
	"rel_neridia": {"nome": "Ponta do Tridente", "cor": Color(0.35, 0.9, 1.0), "forma": "nucleo", "raridade": "reliquia",
		"desc": "O que restou do tridente de Talassor. Ainda concentra a pressão do abismo numa só ponta."},
	"rel_rota_cinturao": {"nome": "Bússola Corsária", "cor": Color(0.95, 0.78, 0.42), "forma": "nucleo", "raridade": "reliquia",
		"desc": "O navegador da fragata pirata do Cinturão. Fareja sinais que ninguém deveria ouvir."},
	"rel_verdania": {"nome": "Ferrão da Rainha", "cor": Color(1.0, 0.62, 0.15), "forma": "nucleo", "raridade": "reliquia",
		"desc": "O ferrão da Imperatriz da Colmeia. Divide um único golpe em muitos."},
	"rel_rota_nebulosa": {"nome": "Olho da Nebulosa", "cor": Color(1.0, 0.32, 0.5), "forma": "nucleo", "raridade": "reliquia",
		"desc": "A lente de cristal da sentinela da fronteira. Dobra correntes iônicas."},
	"rel_ferrum": {"nome": "Selo da Grande Forja", "cor": Color(0.95, 0.6, 0.3), "forma": "nucleo", "raridade": "reliquia",
		"desc": "O selo de comando do Grande Soldador. Abre os projetos secretos da Legião."},
	"rel_rota_cinzas": {"nome": "Placa do Fornalha", "cor": Color(1.0, 0.45, 0.18), "forma": "nucleo", "raridade": "reliquia",
		"desc": "Placa do reator do Encouraçado Fornalha. Ainda quente ao toque."},
	"rel_ignea": {"nome": "Coração de Obsidiana", "cor": Color(1.0, 0.3, 0.05), "forma": "nucleo", "raridade": "reliquia",
		"desc": "O núcleo de Ignar, petrificado por fora. Arde por dentro."},
	"rel_rota_glacial": {"nome": "Núcleo de Cometa", "cor": Color(0.6, 0.9, 1.0), "forma": "nucleo", "raridade": "reliquia",
		"desc": "O reator escavado no coração do Cometa-Fortaleza."},
	"rel_glacialis": {"nome": "Escama de Bórea", "cor": Color(0.75, 0.95, 1.0), "forma": "nucleo", "raridade": "reliquia",
		"desc": "Escama da Serpente do Inverno. Nenhum disparo conhecido a atravessa."},
	"rel_rota_deserto": {"nome": "Ferrão de Plasma", "cor": Color(1.0, 0.9, 0.5), "forma": "nucleo", "raridade": "reliquia",
		"desc": "Fragmento vivo da Arraia de Plasma. Repele energia como um espelho."},
	"rel_arenaria": {"nome": "Cetro de Kheprax", "cor": Color(1.0, 0.78, 0.3), "forma": "nucleo", "raridade": "reliquia",
		"desc": "O cetro de bronze do Escaravelho-Rei. Bebe a luz do sol."},
	"rel_rota_cristal": {"nome": "Cabeça da Hidra", "cor": Color(0.8, 0.55, 1.0), "forma": "nucleo", "raridade": "reliquia",
		"desc": "Uma das três cabeças da Hidra de Cristal. Ainda canta baixinho."},
	"rel_cristalis": {"nome": "Fragmento do Arquiteto", "cor": Color(0.95, 0.85, 1.0), "forma": "nucleo", "raridade": "reliquia",
		"desc": "Um estilhaço da mente de cristal que governava Ártemis."},
}

## Fragmento típico de cada fase (o "mundo" da fase).
const FRAGMENTO_DA_FASE := {
	"neridia": "perola", "verdania": "ambar", "ferrum": "liga", "ignea": "brasa", "glacialis": "gelo",
	"arenaria": "vidro", "cristalis": "prisma", "rota_nebulosa": "poeira", "rota_cinturao": "sucata",
	"rota_cinzas": "brasa", "rota_glacial": "gelo", "rota_deserto": "vidro", "rota_cristal": "prisma",
}

# -----------------------------------------------------------------------------
#  ARMAS (dados para a interface; o disparo em si fica em NaveJogador._atirar)
#  poder = dano por segundo no nível 1; cadência em tiros/s; cobertura 0-100
# -----------------------------------------------------------------------------
const ARMAS := {
	"padrao": {"nome": "LASER", "poder": 7.7, "cadencia": 7.7, "cobertura": 8.0, "perfuracao": 0.0},
	"duplo": {"nome": "LASER DUPLO", "poder": 16.7, "cadencia": 8.3, "cobertura": 30.0, "perfuracao": 0.0},
	"leque": {"nome": "LEQUE", "poder": 18.0, "cadencia": 6.7, "cobertura": 75.0, "perfuracao": 0.0},
	"feixe": {"nome": "FEIXE", "poder": 10.6, "cadencia": 5.9, "cobertura": 8.0, "perfuracao": 80.0},
	"canhao": {"nome": "PLASMA", "poder": 16.4, "cadencia": 4.5, "cobertura": 14.0, "perfuracao": 0.0},
	"repetidora": {"nome": "REPETIDORA", "poder": 26.7, "cadencia": 13.3, "cobertura": 30.0, "perfuracao": 0.0},
	"prisma": {"nome": "LANÇA", "poder": 26.5, "cadencia": 5.9, "cobertura": 55.0, "perfuracao": 60.0},
}

# -----------------------------------------------------------------------------
#  ITENS EQUIPÁVEIS
#  "atrib": chave = define; "+chave" = soma; "*chave" = multiplica.
#  "custo": {"est": estelares, <fragmento>: quantidade}; "req": fase a concluir.
# -----------------------------------------------------------------------------
const ITENS := {
	# ARMAS ------------------------------------------------------------------
	"laser_padrao": {"nome": "Laser de Pulso TEG-1", "slot": "arma", "inicial": true, "atrib": {"arma": "padrao"}, "custo": {}, "req": "",
		"desc": "O laser de serviço da TEG. Preciso, confiável e sem surpresas. Os módulos de laser coletados em voo aumentam o nível."},
	"laser_duplo": {"nome": "Laser Duplo L-2", "slot": "arma", "atrib": {"arma": "duplo"}, "custo": {"est": 700, "sucata": 6, "perola": 3}, "req": "neridia",
		"desc": "Dois emissores sincronizados nas raízes das asas. Começa onde o laser comum termina."},
	"feixe_perfurante": {"nome": "Feixe Perfurante", "slot": "arma", "atrib": {"arma": "feixe"}, "custo": {"est": 1400, "perola": 6, "sucata": 8, "rel_neridia": 1}, "req": "neridia",
		"desc": "Lança de partículas que atravessa vários alvos alinhados antes de se dissipar. Feita com a ponta do tridente de Talassor."},
	"laser_leque": {"nome": "Laser em Leque", "slot": "arma", "atrib": {"arma": "leque"}, "custo": {"est": 1600, "ambar": 6, "sucata": 6, "rel_verdania": 1}, "req": "verdania",
		"desc": "Um prisma de dispersão abre o disparo em leque. Feito para enxames — menos dano por feixe."},
	"canhao_plasma": {"nome": "Canhão de Plasma", "slot": "arma", "atrib": {"arma": "canhao"}, "custo": {"est": 2400, "liga": 8, "nucleo": 1, "rel_ferrum": 1}, "req": "ferrum",
		"desc": "Projéteis pesados de plasma confinado, desenhados nas forjas da Legião. Lento — e desmonta blindagem."},
	"repetidora_armada": {"nome": "Repetidora da Armada", "slot": "arma", "atrib": {"arma": "repetidora"}, "custo": {"est": 3200, "armada": 8, "sucata": 10, "rel_rota_cinzas": 1}, "req": "rota_cinzas",
		"desc": "Arma de bordo capturada da Armada Suprema e reconfigurada pela TEG. Cadência brutal."},
	"lanca_prismatica": {"nome": "Lança Prismática", "slot": "arma", "atrib": {"arma": "prisma"}, "custo": {"est": 4800, "prisma": 10, "nucleo": 2, "rel_cristalis": 1}, "req": "cristalis",
		"desc": "Leque de feixes perfurantes afinados pelo canto dos cristais. A arma mais avançada que a TEG já montou."},
	# ESCUDOS ----------------------------------------------------------------
	"escudo_mk1": {"nome": "Defletor Mk I", "slot": "escudo", "inicial": true, "atrib": {"escudo_max": 100.0}, "custo": {}, "req": "",
		"desc": "Gerador de escudo padrão da frota. Segura o suficiente para voltar para casa."},
	"escudo_mk2": {"nome": "Defletor Mk II", "slot": "escudo", "atrib": {"escudo_max": 130.0}, "custo": {"est": 600, "sucata": 5, "perola": 2}, "req": "",
		"desc": "Bobinas de Pérola Abissal no lugar do cobre. Trinta por cento a mais de escudo."},
	"escudo_regen": {"nome": "Escudo Regenerativo", "slot": "escudo", "atrib": {"escudo_max": 115.0, "regen_escudo": 3.0}, "custo": {"est": 1300, "ambar": 6, "sucata": 4}, "req": "verdania",
		"desc": "Uma película de Âmbar Vivo recompõe o escudo sozinha depois de três segundos sem levar dano."},
	"escudo_mk3": {"nome": "Defletor Mk III", "slot": "escudo", "atrib": {"escudo_max": 165.0}, "custo": {"est": 2200, "liga": 6, "nucleo": 1}, "req": "ferrum",
		"desc": "Gerador militar alimentado por um núcleo de tirano. Escudo de nave de linha num caça."},
	"barreira_gelo": {"nome": "Barreira de Gelo Eterno", "slot": "escudo", "atrib": {"escudo_max": 150.0, "regen_escudo": 1.5, "+reducao_dano": 0.08},
		"custo": {"est": 3000, "gelo": 8, "rel_glacialis": 1}, "req": "glacialis",
		"desc": "Lâminas de Gelo Eterno em volta da escama de Bórea. Regenera devagar e amortece cada impacto."},
	"egide_armada": {"nome": "Égide da Armada", "slot": "escudo", "atrib": {"escudo_max": 200.0, "regen_escudo": 1.0}, "custo": {"est": 4200, "armada": 12, "nucleo": 2, "rel_rota_deserto": 1}, "req": "rota_deserto",
		"desc": "O escudo das naves-capitânias da Armada, encolhido para caber num caça. Quase intransponível."},
	# PROPULSORES ------------------------------------------------------------
	"motor_padrao": {"nome": "Propulsor de Serviço", "slot": "motor", "inicial": true, "atrib": {}, "custo": {}, "req": "",
		"desc": "Propulsor duplo padrão da X-1. Turbo e freio consomem a mesma reserva de energia."},
	"turbo_mk1": {"nome": "Turbo Mk I", "slot": "motor", "atrib": {"energia_max": 130.0, "regen_energia": 22.0}, "custo": {"est": 500, "sucata": 6}, "req": "",
		"desc": "Capacitores maiores e linhas de combustível reforçadas. Mais turbo, recarga mais rápida."},
	"turbo_mk2": {"nome": "Turbo Mk II", "slot": "motor", "atrib": {"energia_max": 160.0, "regen_energia": 26.0, "*vel_lateral_mult": 1.05}, "custo": {"est": 1400, "sucata": 8, "liga": 4}, "req": "ferrum",
		"desc": "Bocais de Liga de Ferrum que aguentam o dobro da temperatura. A nave responde mais rápido."},
	"propulsor_ionico": {"nome": "Propulsor Iônico", "slot": "motor", "atrib": {"energia_max": 120.0, "regen_energia": 24.0, "*vel_lateral_mult": 1.22},
		"custo": {"est": 1800, "poeira": 8, "rel_rota_nebulosa": 1}, "req": "rota_nebulosa",
		"desc": "Jatos laterais de plasma iônico, focalizados pelo Olho da Nebulosa. Desvios muito mais bruscos."},
	"poscombustor_igneo": {"nome": "Pós-combustor Ígneo", "slot": "motor", "atrib": {"energia_max": 150.0, "regen_energia": 36.0, "*vel_lateral_mult": 1.1},
		"custo": {"est": 2600, "brasa": 8, "rel_ignea": 1}, "req": "ignea",
		"desc": "O Coração de Obsidiana reacende o turbo quase sem pausa. Energia que não acaba."},
	# CASCOS -----------------------------------------------------------------
	"casco_padrao": {"nome": "Casco de Serviço", "slot": "casco", "inicial": true, "atrib": {}, "custo": {}, "req": "",
		"desc": "Fuselagem padrão em liga leve. Rápida, mas sem proteção extra."},
	"couraca_abissal": {"nome": "Couraça Abissal", "slot": "casco", "atrib": {"+reducao_dano": 0.08, "+escudo_max": 10.0}, "custo": {"est": 700, "perola": 5, "sucata": 4}, "req": "neridia",
		"desc": "Placas moldadas para a pressão do fundo do mar de Nerídia. Leves e resistentes."},
	"blindagem_ferrum": {"nome": "Blindagem de Ferrum", "slot": "casco", "atrib": {"+reducao_dano": 0.18, "*vel_lateral_mult": 0.94}, "custo": {"est": 1600, "liga": 8, "sucata": 6}, "req": "ferrum",
		"desc": "Aço de forja da Legião sobre a fuselagem inteira. Muito mais dura — e um pouco mais pesada."},
	"placas_solares": {"nome": "Placas de Vidro Solar", "slot": "casco", "atrib": {"+reducao_dano": 0.12, "+regen_energia": 8.0, "*vel_lateral_mult": 1.04},
		"custo": {"est": 2400, "vidro": 8, "rel_arenaria": 1}, "req": "arenaria",
		"desc": "Vidro Solar fundido sobre o casco: blinda e recarrega a energia do turbo com a luz das estrelas."},
	"casco_prismatico": {"nome": "Casco Prismático", "slot": "casco", "atrib": {"+reducao_dano": 0.25, "*dano_mult": 1.1}, "custo": {"est": 3800, "prisma": 8, "nucleo": 1, "rel_rota_cristal": 1}, "req": "rota_cristal",
		"desc": "Cristal cantante entrelaçado na estrutura. Dispersa disparos inimigos e ressoa com as suas armas."},
	# MÓDULOS ----------------------------------------------------------------
	"ima_estelares": {"nome": "Ímã de Estelares", "slot": "modulo", "atrib": {"ima_raio": 26.0}, "custo": {"est": 350, "sucata": 4}, "req": "",
		"desc": "Campo magnético de coleta. Puxa chips de estelares e fragmentos de muito mais longe."},
	"paiol_extra": {"nome": "Paiol de Bombas", "slot": "modulo", "atrib": {"+bombas_iniciais": 2, "+bombas_max": 3}, "custo": {"est": 600, "sucata": 6}, "req": "",
		"desc": "Compartimento extra no ventre. Decola com duas bombas a mais e carrega até doze."},
	"radar_capsulas": {"nome": "Radar de Cápsulas", "slot": "modulo", "atrib": {"radar": true}, "custo": {"est": 900, "perola": 3, "rel_rota_cinturao": 1}, "req": "rota_cinturao",
		"desc": "Rastreia o sinal das cápsulas-prisão. Cada cápsula aberta rende o dobro de estelares e sempre um fragmento."},
	"calibrador_laser": {"nome": "Calibrador de Disparo", "slot": "modulo", "atrib": {"laser_inicial": 2}, "custo": {"est": 1100, "ambar": 4, "sucata": 6}, "req": "verdania",
		"desc": "Ajuste fino dos emissores. A arma principal decola já no nível 2."},
	"coletor_fragmentos": {"nome": "Coletor de Fragmentos", "slot": "modulo", "atrib": {"*sorte_fragmento": 1.6}, "custo": {"est": 1500, "poeira": 5, "sucata": 6}, "req": "rota_nebulosa",
		"desc": "Sensores de ressonância localizam fragmentos nos destroços. Sessenta por cento a mais de fragmentos."},
	"gerador_auxiliar": {"nome": "Gerador Auxiliar", "slot": "modulo", "atrib": {"+regen_energia": 8.0, "+escudo_max": 15.0}, "custo": {"est": 2000, "liga": 5, "gelo": 3, "rel_rota_glacial": 1}, "req": "rota_glacial",
		"desc": "Um reator de cometa em miniatura. Mais escudo e recarga de energia mais rápida."},
	"nucleo_domado": {"nome": "Núcleo de Tirano Domado", "slot": "modulo", "atrib": {"*dano_mult": 1.2}, "custo": {"est": 2800, "nucleo": 3}, "req": "ferrum",
		"desc": "Três núcleos de tirano acorrentados num estabilizador. Vinte por cento a mais de dano em todas as armas."},
	# NAVES ------------------------------------------------------------------
	# Não se fabricam: a X-1 é a nave de serviço; a X-2 Harpia é entregue na
	# história depois do ataque à Estação Aurora (Inventario.entregar_nave) e
	# vem pronta no simulador (Aventura). "perfil" = id em Cabine.PERFIS.
	"nave_x1": {"nome": "Caça X-1", "slot": "nave", "inicial": true, "perfil": "x1", "atrib": {}, "custo": {}, "req": "",
		"desc": "O caça de exploração da TEG. Leve, rápido e de canopi panorâmico: vê tudo e escapa de quase tudo."},
	"nave_harpia": {"nome": "X-2 Harpia", "slot": "nave", "perfil": "harpia", "entrega": true,
		"atrib": {"+escudo_max": 30.0, "+reducao_dano": 0.06, "*dano_mult": 1.12, "*vel_lateral_mult": 0.9},
		"custo": {}, "req": "ferrum",
		"desc": "Caça pesado terminado às pressas na nave-hospital Esperança, com a liga e os projetos que o Selo da Grande Forja abriu. Mais escudo, blindagem e poder de fogo — e menos agilidade. Canopi blindado: menos vidro, mais chance de voltar."},
}

# -----------------------------------------------------------------------------
#  PINTURAS: parâmetros do shader "casco" por campo ("casco", "escuro", "acento")
# -----------------------------------------------------------------------------
const PINTURAS := {
	"teg_padrao": {"nome": "TEG Padrão", "inicial": true, "custo": {}, "req": "",
		"desc": "Branco de serviço com filetes laranja da Tropa de Exploração Galáctica.",
		"cores": [Color(0.86, 0.88, 0.91), Color(0.15, 0.16, 0.18), Color(1.0, 0.4, 0.07)]},
	"corvo_negro": {"nome": "Corvo Negro", "custo": {"est": 450}, "req": "",
		"desc": "Grafite fosco com filetes carmesim. Some no escuro do espaço profundo.",
		"cores": [Color(0.1, 0.105, 0.115), Color(0.035, 0.037, 0.042), Color(0.72, 0.04, 0.05)],
		"casco": {"cor_ventre": Color(0.07, 0.075, 0.085), "metal": 0.45, "rugos": 0.46, "desgaste": 0.6, "cor_metal": Color(0.42, 0.43, 0.46)},
		"acento": {"cor_ventre": Color(0.5, 0.03, 0.04)}},
	"aurora": {"nome": "Aurora", "custo": {"est": 600, "sucata": 3}, "req": "",
		"desc": "Branco-pérola e azul-petróleo, as cores da Estação Aurora.",
		"cores": [Color(0.93, 0.94, 0.95), Color(0.11, 0.17, 0.24), Color(0.08, 0.72, 0.68)],
		"casco": {"cor_ventre": Color(0.74, 0.76, 0.8), "rugos": 0.28, "desgaste": 0.5},
		"escuro": {"cor_ventre": Color(0.08, 0.12, 0.18)},
		"acento": {"cor_ventre": Color(0.05, 0.5, 0.48)}},
	"abissal": {"nome": "Abissal", "custo": {"est": 900, "perola": 4}, "req": "neridia",
		"desc": "Azul-marinho profundo com linhas de painel iluminadas pela Pérola Abissal.",
		"cores": [Color(0.05, 0.12, 0.25), Color(0.02, 0.04, 0.07), Color(0.2, 0.85, 1.0)],
		"casco": {"cor_ventre": Color(0.03, 0.07, 0.15), "metal": 0.5, "rugos": 0.3, "cor_emissao": Color(0.2, 0.75, 1.0), "emissao": 0.9, "pulso": 1.1},
		"acento": {"cor_ventre": Color(0.1, 0.55, 0.8), "emissao_base": 0.35}},
	"cacador": {"nome": "Caçador Verdano", "custo": {"est": 900, "ambar": 4}, "req": "verdania",
		"desc": "Verde-oliva de selva com faixas de âmbar. Camuflagem de quem caça vespas gigantes.",
		"cores": [Color(0.23, 0.27, 0.15), Color(0.1, 0.1, 0.07), Color(0.95, 0.55, 0.1)],
		"casco": {"cor_ventre": Color(0.42, 0.38, 0.27), "rugos": 0.55, "sujeira": 0.75, "desgaste": 1.0},
		"acento": {"cor_ventre": Color(0.7, 0.4, 0.08)}},
	"ferrugem": {"nome": "Ferrugem", "custo": {"est": 1100, "liga": 4}, "req": "ferrum",
		"desc": "Aço oxidado com faixas de advertência. A nave de quem voltou de Ferrum.",
		"cores": [Color(0.4, 0.2, 0.11), Color(0.12, 0.1, 0.09), Color(0.95, 0.66, 0.08)],
		"casco": {"cor_ventre": Color(0.3, 0.16, 0.09), "cor_metal": Color(0.62, 0.55, 0.48), "metal": 0.35, "rugos": 0.62, "desgaste": 1.7, "sujeira": 0.9},
		"escuro": {"desgaste": 1.3, "sujeira": 0.7},
		"acento": {"cor_ventre": Color(0.75, 0.5, 0.05), "desgaste": 1.6}},
	"obsidiana": {"nome": "Obsidiana Ígnea", "custo": {"est": 1500, "brasa": 5}, "req": "ignea",
		"desc": "Preto vulcânico com veios de magma vivo correndo pelas juntas do casco.",
		"cores": [Color(0.05, 0.045, 0.045), Color(0.02, 0.02, 0.02), Color(1.0, 0.38, 0.05)],
		"casco": {"cor_ventre": Color(0.035, 0.03, 0.03), "metal": 0.6, "rugos": 0.22, "cor_emissao": Color(1.0, 0.35, 0.05), "emissao": 1.4, "pulso": 1.6, "paineis": 0.6},
		"acento": {"cor_ventre": Color(0.8, 0.25, 0.03), "emissao_base": 0.55}},
	"geada": {"nome": "Geada", "custo": {"est": 1500, "gelo": 5}, "req": "glacialis",
		"desc": "Branco-gelo e azul glacial, com um brilho frio nas arestas.",
		"cores": [Color(0.8, 0.88, 0.95), Color(0.22, 0.3, 0.4), Color(0.45, 0.85, 1.0)],
		"casco": {"cor_ventre": Color(0.6, 0.7, 0.82), "rugos": 0.2, "metal": 0.35, "cor_borda": Color(0.6, 0.9, 1.0), "borda": 0.35},
		"acento": {"cor_ventre": Color(0.3, 0.6, 0.85)}},
	"solar": {"nome": "Solar", "custo": {"est": 1700, "vidro": 5}, "req": "arenaria",
		"desc": "Dourado de areia polida e carmesim de faraó. Para pilotos que não sabem passar despercebidos.",
		"cores": [Color(0.78, 0.6, 0.3), Color(0.16, 0.1, 0.06), Color(0.7, 0.06, 0.05)],
		"casco": {"cor_ventre": Color(0.62, 0.46, 0.22), "cor_metal": Color(0.95, 0.85, 0.6), "metal": 0.75, "rugos": 0.24},
		"acento": {"cor_ventre": Color(0.5, 0.04, 0.03)}},
	"prismatica": {"nome": "Prismática", "custo": {"est": 2300, "prisma": 6}, "req": "cristalis",
		"desc": "Branco nacarado que se acende em violeta e rosa conforme a luz bate no casco.",
		"cores": [Color(0.9, 0.88, 0.95), Color(0.2, 0.14, 0.3), Color(0.9, 0.4, 1.0)],
		"casco": {"cor_ventre": Color(0.75, 0.7, 0.86), "rugos": 0.16, "metal": 0.4, "cor_borda": Color(0.95, 0.45, 1.0), "borda": 0.8},
		"acento": {"cor_ventre": Color(0.6, 0.25, 0.8), "emissao_base": 0.4}},
	"armada_capturada": {"nome": "Armada Capturada", "custo": {"est": 2800, "armada": 8, "nucleo": 1}, "req": "rota_cinzas",
		"desc": "Obsidiana espelhada, veios violeta e filetes de ouro: as cores do inimigo, agora a favor da TEG.",
		"cores": [Color(0.035, 0.03, 0.05), Color(0.02, 0.018, 0.03), Color(1.0, 0.74, 0.3)],
		"casco": {"cor_ventre": Color(0.03, 0.025, 0.04), "cor_metal": Color(0.32, 0.26, 0.42), "metal": 0.85, "rugos": 0.13, "desgaste": 0.25,
			"cor_emissao": Color(0.65, 0.25, 1.0), "emissao": 1.0, "pulso": 1.2, "cor_borda": Color(0.75, 0.45, 1.0), "borda": 0.3},
		"escuro": {"metal": 0.8, "rugos": 0.15},
		"acento": {"cor_ventre": Color(0.85, 0.6, 0.22), "metal": 0.95, "rugos": 0.2, "cor_metal": Color(1.0, 0.85, 0.5)}},
}

## Cores do propulsor (chama e bocal aceso).
const CORES_MOTOR := {
	"motor_azul": {"nome": "Azul TEG", "cor": Color(0.25, 0.6, 1.0), "inicial": true, "custo": {}, "req": "", "desc": "Chama de deutério padrão da frota."},
	"motor_branco": {"nome": "Branco Estelar", "cor": Color(0.82, 0.88, 1.0), "custo": {"est": 250}, "req": "", "desc": "Queima limpa, quase sem cor. Sinal de motor bem regulado."},
	"motor_verde": {"nome": "Verde Esmeralda", "cor": Color(0.2, 1.0, 0.5), "custo": {"est": 350, "ambar": 1}, "req": "verdania", "desc": "Aditivo de Âmbar Vivo no combustível."},
	"motor_ambar": {"nome": "Âmbar", "cor": Color(1.0, 0.58, 0.14), "custo": {"est": 350, "sucata": 2}, "req": "", "desc": "Mistura rica, chama quente. Os veteranos juram que empurra mais."},
	"motor_carmesim": {"nome": "Carmesim", "cor": Color(1.0, 0.16, 0.22), "custo": {"est": 500, "poeira": 2}, "req": "rota_nebulosa", "desc": "Poeira da Nebulosa Carmesim queimando no bocal."},
	"motor_ouro": {"nome": "Ouro Solar", "cor": Color(1.0, 0.8, 0.3), "custo": {"est": 650, "vidro": 2}, "req": "arenaria", "desc": "Vidro Solar vaporizado no pós-combustor."},
	"motor_violeta": {"nome": "Violeta da Armada", "cor": Color(0.62, 0.25, 1.0), "custo": {"est": 800, "armada": 2}, "req": "rota_cinzas", "desc": "Injetores capturados da Armada Suprema. Assusta quem vê pelo retrovisor."},
}

## Atributos padrão da X-1 (sem nada equipado além do inicial).
const BASE := {
	"escudo_max": 100.0, "energia_max": 100.0, "regen_energia": 18.0, "vel_lateral_mult": 1.0,
	"reducao_dano": 0.0, "dano_mult": 1.0, "laser_inicial": 1, "bombas_iniciais": 3, "bombas_max": 9,
	"ima_raio": 11.0, "regen_escudo": 0.0, "sorte_fragmento": 1.0, "radar": false, "arma": "padrao",
}

static var _ultimo_estado: Dictionary = {}
static var _cache_mats: Dictionary = {}
static var _rng := RandomNumberGenerator.new()
static var _rng_pronto := false


# -----------------------------------------------------------------------------
#  Estado salvo
# -----------------------------------------------------------------------------
static func _estado() -> Dictionary:
	var p: Dictionary = Game.progresso
	if Game.aventura_ativa:
		p = Game.geral  # o simulador tem o próprio hangar, com tudo liberado
		if not p.get("inventario_aventura") is Dictionary:
			p["inventario_aventura"] = {}
		var ea: Dictionary = p["inventario_aventura"]
		if not is_same(ea, _ultimo_estado):
			_liberar_tudo(ea)
			_normalizar(ea)
			_ultimo_estado = ea
		return ea
	if not p.get("inventario") is Dictionary:
		p["inventario"] = {}
	var e: Dictionary = p["inventario"]
	if not is_same(e, _ultimo_estado):
		_normalizar(e)
		_ultimo_estado = e
	return e


## Inventário do simulador: todas as peças, pinturas e propulsores.
static func _liberar_tudo(e: Dictionary) -> void:
	e["itens"] = ITENS.keys()
	e["pinturas"] = PINTURAS.keys()
	e["motores"] = CORES_MOTOR.keys()
	e["estelares"] = maxi(int(e.get("estelares", 0)), 999999)


## O JSON devolve números como float e pode vir de versões antigas: arruma tudo.
static func _normalizar(e: Dictionary) -> void:
	e["estelares"] = maxi(int(e.get("estelares", 0)), 0)
	var frag := {}
	if e.get("fragmentos") is Dictionary:
		for k in e["fragmentos"]:
			var n := int(e["fragmentos"][k])
			if n > 0 and FRAGMENTOS.has(str(k)):
				frag[str(k)] = n
	e["fragmentos"] = frag
	for chave: String in ["itens", "pinturas", "motores"]:
		var lista: Array = []
		if e.get(chave) is Array:
			for v in e[chave]:
				if not lista.has(str(v)):
					lista.append(str(v))
		e[chave] = lista
	for id in ITENS:
		if bool(ITENS[id].get("inicial", false)) and not (e["itens"] as Array).has(id):
			(e["itens"] as Array).append(id)
	if not (e["pinturas"] as Array).has(PINTURA_PADRAO):
		(e["pinturas"] as Array).append(PINTURA_PADRAO)
	if not (e["motores"] as Array).has(MOTOR_PADRAO):
		(e["motores"] as Array).append(MOTOR_PADRAO)
	var eq := {}
	if e.get("equipado") is Dictionary:
		for s in e["equipado"]:
			eq[str(s)] = str(e["equipado"][s])
	for s in SLOTS:
		var id := str(eq.get(s, PADRAO[s]))
		if id != "" and (not ITENS.has(id) or str(ITENS[id]["slot"]) != s or not (e["itens"] as Array).has(id)):
			id = PADRAO[s]
		eq[s] = id
	e["equipado"] = eq
	# jogos salvos de antes da Harpia: quem já viu o ataque à Aurora recebe a nave
	if is_same(e, Game.progresso.get("inventario")) and bool(Game.progresso.get("ataque_visto", false)) \
			and not (e["itens"] as Array).has("nave_harpia"):
		(e["itens"] as Array).append("nave_harpia")
	var pint := str(e.get("pintura", PINTURA_PADRAO))
	e["pintura"] = pint if PINTURAS.has(pint) and (e["pinturas"] as Array).has(pint) else PINTURA_PADRAO
	var mot := str(e.get("motor_cor", MOTOR_PADRAO))
	e["motor_cor"] = mot if CORES_MOTOR.has(mot) and (e["motores"] as Array).has(mot) else MOTOR_PADRAO


static func salvar() -> void:
	Game.salvar()


# -----------------------------------------------------------------------------
#  Estelares (moeda) e fragmentos
# -----------------------------------------------------------------------------
static func estelares() -> int:
	return int(_estado()["estelares"])


static func adicionar_estelares(n: int, gravar: bool = true) -> void:
	var e := _estado()
	e["estelares"] = maxi(int(e["estelares"]) + n, 0)
	if gravar:
		salvar()


static func fragmentos(id: String) -> int:
	return int((_estado()["fragmentos"] as Dictionary).get(id, 0))


static func adicionar_fragmento(id: String, n: int = 1, gravar: bool = true) -> void:
	if not FRAGMENTOS.has(id):
		return
	var f: Dictionary = _estado()["fragmentos"]
	var total := maxi(int(f.get(id, 0)) + n, 0)
	if total > 0:
		f[id] = total
	else:
		f.erase(id)
	if gravar:
		salvar()


## Todos os fragmentos possuídos {id: n}, na ordem do catálogo.
static func todos_fragmentos() -> Dictionary:
	var f: Dictionary = _estado()["fragmentos"]
	var r := {}
	for id in FRAGMENTOS:
		if int(f.get(id, 0)) > 0:
			r[id] = int(f[id])
	return r


static func nome_fragmento(id: String) -> String:
	return str(FRAGMENTOS[id]["nome"]) if FRAGMENTOS.has(id) else id


static func cor_fragmento(id: String) -> Color:
	return FRAGMENTOS[id]["cor"] if FRAGMENTOS.has(id) else Color.WHITE


static func eh_reliquia(id: String) -> bool:
	return FRAGMENTOS.has(id) and str(FRAGMENTOS[id]["raridade"]) == "reliquia"


## 12450 -> "12.450"
static func formatar(n: int) -> String:
	var s := str(absi(n))
	var r := ""
	while s.length() > 3:
		r = "." + s.substr(s.length() - 3) + r
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + r


# -----------------------------------------------------------------------------
#  Catálogo unificado (itens, pinturas e cores de propulsor)
# -----------------------------------------------------------------------------
static func _dados(id: String) -> Dictionary:
	if ITENS.has(id):
		return ITENS[id]
	if PINTURAS.has(id):
		return PINTURAS[id]
	if CORES_MOTOR.has(id):
		return CORES_MOTOR[id]
	return {}


static func inicial(id: String) -> bool:
	return bool(_dados(id).get("inicial", false))


static func existe(id: String) -> bool:
	return not _dados(id).is_empty()


static func nome(id: String) -> String:
	return str(_dados(id).get("nome", id))


static func descricao(id: String) -> String:
	return str(_dados(id).get("desc", ""))


## "arma", "escudo"... para itens; "pintura" ou "motor_cor" para o resto.
static func slot_de(id: String) -> String:
	if ITENS.has(id):
		return str(ITENS[id]["slot"])
	if PINTURAS.has(id):
		return "pintura"
	if CORES_MOTOR.has(id):
		return "motor_cor"
	return ""


static func custo(id: String) -> Dictionary:
	return _dados(id).get("custo", {})


static func requisito(id: String) -> String:
	return str(_dados(id).get("req", ""))


static func itens_do_slot(slot: String) -> Array:
	var r: Array = []
	match slot:
		"pintura":
			r = PINTURAS.keys()
		"motor_cor":
			r = CORES_MOTOR.keys()
		_:
			for id in ITENS:
				if str(ITENS[id]["slot"]) == slot:
					r.append(id)
	return r


static func possui(id: String) -> bool:
	var e := _estado()
	match slot_de(id):
		"pintura":
			return (e["pinturas"] as Array).has(id)
		"motor_cor":
			return (e["motores"] as Array).has(id)
		"":
			return false
	return (e["itens"] as Array).has(id)


static func equipado(slot: String) -> String:
	var e := _estado()
	match slot:
		"pintura":
			return str(e["pintura"])
		"motor_cor":
			return str(e["motor_cor"])
	return str((e["equipado"] as Dictionary).get(slot, ""))


static func esta_equipado(id: String) -> bool:
	var s := slot_de(id)
	return s != "" and equipado(s) == id


## Requisito de progresso cumprido? (fase concluída)
static func liberado(id: String) -> bool:
	if Game.aventura_ativa:
		return true
	var req := requisito(id)
	return req == "" or Game.concluido(req)


## Texto do bloqueio ("" se liberado).
static func motivo_bloqueio(id: String) -> String:
	if bool(_dados(id).get("entrega", false)) and not possui(id):
		return "Siga a história até o ataque à Estação Aurora"
	if liberado(id):
		return ""
	var req := requisito(id)
	return "Conclua %s" % GameData.nome_de(req)


## O que falta {chave: quantidade} ("est" = estelares).
static func falta(id: String) -> Dictionary:
	var r := {}
	var c := custo(id)
	for k in c:
		var tem := estelares() if k == "est" else fragmentos(k)
		if tem < int(c[k]):
			r[k] = int(c[k]) - tem
	return r


static func pode_fabricar(id: String) -> bool:
	return existe(id) and not possui(id) and liberado(id) and falta(id).is_empty() and not bool(_dados(id).get("entrega", false))


## Estado para a interface: "equipado", "possui", "fabricar", "insuficiente", "bloqueado".
static func estado_item(id: String) -> String:
	if possui(id):
		return "equipado" if esta_equipado(id) else "possui"
	if not liberado(id) or bool(_dados(id).get("entrega", false)):
		return "bloqueado"
	return "fabricar" if falta(id).is_empty() else "insuficiente"


## Gasta os recursos e adiciona o item ao hangar. Não equipa.
static func fabricar(id: String) -> bool:
	if not pode_fabricar(id):
		return false
	var e := _estado()
	var c := custo(id)
	for k in c:
		if k == "est":
			e["estelares"] = int(e["estelares"]) - int(c[k])
		else:
			adicionar_fragmento(k, -int(c[k]), false)
	match slot_de(id):
		"pintura":
			(e["pinturas"] as Array).append(id)
		"motor_cor":
			(e["motores"] as Array).append(id)
		_:
			(e["itens"] as Array).append(id)
	salvar()
	return true


static func equipar(id: String) -> bool:
	if not possui(id):
		return false
	var e := _estado()
	match slot_de(id):
		"pintura":
			e["pintura"] = id
		"motor_cor":
			e["motor_cor"] = id
		_:
			(e["equipado"] as Dictionary)[slot_de(id)] = id
	salvar()
	return true


## Nave equipada: o perfil dela em Cabine.PERFIS ("x1", "harpia").
static func nave_equipada() -> String:
	return str(ITENS.get(equipado("nave"), ITENS["nave_x1"]).get("perfil", "x1"))


## Entrega uma nave (a história dá, não se fabrica) e já a equipa.
static func entregar_nave(id: String) -> void:
	if not ITENS.has(id):
		return
	var e := _estado()
	if not (e["itens"] as Array).has(id):
		(e["itens"] as Array).append(id)
	(e["equipado"] as Dictionary)[slot_de(id)] = id
	salvar()


## Só o módulo pode ficar vazio.
static func desequipar(slot: String) -> void:
	if slot != "modulo":
		return
	(_estado()["equipado"] as Dictionary)["modulo"] = ""
	salvar()


# -----------------------------------------------------------------------------
#  Atributos finais da nave
# -----------------------------------------------------------------------------
## simular = {slot: id} troca peças só para a comparação (hangar).
static func config_nave(simular: Dictionary = {}) -> Dictionary:
	var c := BASE.duplicate()
	var e := _estado()
	var eq: Dictionary = (e["equipado"] as Dictionary).duplicate()
	# depuração: --nave=harpia voa com o caça pedido (e os atributos dele)
	var forcada := "nave_" + str(Game.args.get("nave", ""))
	if Game.args.has("nave") and ITENS.has(forcada):
		eq["nave"] = forcada
	for s in simular:
		eq[s] = simular[s]
	var pecas: Array = []
	for s in SLOTS:
		var id := str(eq.get(s, ""))
		if ITENS.has(id):
			pecas.append(ITENS[id]["atrib"])
	# ordem: valores definidos, depois somas, depois multiplicadores
	for a in pecas:
		for k in a:
			if not str(k).begins_with("+") and not str(k).begins_with("*"):
				c[k] = a[k]
	for a in pecas:
		for k in a:
			if str(k).begins_with("+"):
				var ch := str(k).substr(1)
				c[ch] = c.get(ch, 0) + a[k]
	for a in pecas:
		for k in a:
			if str(k).begins_with("*"):
				var ch := str(k).substr(1)
				c[ch] = float(c.get(ch, 1.0)) * float(a[k])
	c["reducao_dano"] = clampf(float(c["reducao_dano"]), 0.0, 0.6)
	c["laser_inicial"] = clampi(int(c["laser_inicial"]), 1, 3)
	c["bombas_iniciais"] = int(c["bombas_iniciais"])
	c["bombas_max"] = int(c["bombas_max"])
	var pint: Dictionary = PINTURAS.get(str(simular.get("pintura", e["pintura"])), PINTURAS[PINTURA_PADRAO])
	var cores: Array = pint["cores"]
	c["cor_casco"] = cores[0]
	c["cor_secundaria"] = cores[1]
	c["cor_acento"] = cores[2]
	c["cor_motor"] = CORES_MOTOR.get(str(simular.get("motor_cor", e["motor_cor"])), CORES_MOTOR[MOTOR_PADRAO])["cor"]
	c["pintura"] = str(simular.get("pintura", e["pintura"]))
	return c


static func nome_arma(arma: String) -> String:
	return str(ARMAS.get(arma, ARMAS["padrao"])["nome"])


# -----------------------------------------------------------------------------
#  Pintura e cor do propulsor no modelo da X-1 (HD ou procedural de reserva)
# -----------------------------------------------------------------------------
const _CAMPOS_PINTURA := ["casco", "escuro", "acento", "metal"]


static func pintar(modelo: Node3D, pintura_id: String = "", motor_id: String = "") -> void:
	if modelo == null:
		return
	if pintura_id == "":
		pintura_id = equipado("pintura")
	if motor_id == "":
		motor_id = equipado("motor_cor")
	if not PINTURAS.has(pintura_id):
		pintura_id = PINTURA_PADRAO
	if not CORES_MOTOR.has(motor_id):
		motor_id = MOTOR_PADRAO
	var cor_motor: Color = CORES_MOTOR[motor_id]["cor"]
	var pilha: Array = [modelo]
	while not pilha.is_empty():
		var n: Node = pilha.pop_back()
		pilha.append_array(n.get_children())
		if not n is MeshInstance3D:
			continue
		var mi := n as MeshInstance3D
		if mi.has_meta("paleta_campos"):
			mi.material_override = _paleta_pintada(mi, pintura_id, motor_id, cor_motor)
			continue
		if not mi.has_meta("mat_original"):
			if mi.material_override == null:
				continue
			mi.set_meta("mat_original", mi.material_override)
		var orig: Material = mi.get_meta("mat_original")
		var campo := _campo_da_malha(mi, orig)
		if campo == "":
			continue
		if campo == "luz_motor":
			mi.material_override = orig if motor_id == MOTOR_PADRAO else Modelos.brilho(cor_motor.lerp(Color.WHITE, 0.25), 5.0)
		elif pintura_id == PINTURA_PADRAO:
			mi.material_override = orig
		else:
			mi.material_override = _mat_pintado(orig, pintura_id, campo)
	# chamas dos motores
	var mats := _mats_chama(cor_motor)
	for c in modelo.get_meta("chamas", []):
		var mi := c as MeshInstance3D
		if mi == null:
			continue
		mi.material_override = mats[0]
		for f in mi.get_children():
			if f is MeshInstance3D:
				(f as MeshInstance3D).material_override = mats[1]
	modelo.set_meta("pintura", pintura_id)
	modelo.set_meta("motor_cor", motor_id)


## Casco esculpido numa malha só (paleta: uma tinta por campo, ver
## ModelosNaves._paleta): remonta a paleta com os campos pintados.
static func _paleta_pintada(mi: MeshInstance3D, pintura_id: String, motor_id: String, cor_motor: Color) -> Material:
	var campos: PackedStringArray = mi.get_meta("paleta_campos")
	var mats: Dictionary = mi.get_meta("paleta_mats")
	var novos := mats.duplicate()
	for c in campos:
		if not mats.has(c):
			continue
		if c in _CAMPOS_PINTURA and pintura_id != PINTURA_PADRAO:
			novos[c] = _mat_pintado(mats[c], pintura_id, c)
		elif c == "luz_motor" and motor_id != MOTOR_PADRAO:
			novos[c] = Modelos.brilho(cor_motor.lerp(Color.WHITE, 0.25), 5.0)
	return ModelosNaves._paleta(novos, campos)


## Campo de material de uma malha: pelo nome do .glb ("nave_asa_d__acento")
## ou, no modelo procedural de reserva, pela identidade do material.
static func _campo_da_malha(mi: MeshInstance3D, orig: Material) -> String:
	var nome_no := String(mi.name)
	var i := nome_no.find("__")
	if i >= 0:
		var campo := nome_no.substr(i + 2).get_slice("__", 0)
		if campo in _CAMPOS_PINTURA or campo == "luz_motor":
			return campo
		return ""
	if orig == Modelos.mat(Color(0.86, 0.89, 0.93), 0.55, 0.3):
		return "casco"
	if orig == Modelos.mat(Color(0.12, 0.13, 0.16), 0.7, 0.35):
		return "escuro"
	if orig == Modelos.mat(Color(1.0, 0.42, 0.08), 0.3, 0.4, Color(1.0, 0.3, 0.05), 0.5):
		return "acento"
	if orig == Modelos.brilho(Color(0.4, 0.85, 1.0), 5.0):
		return "luz_motor"
	return ""


static func _mat_pintado(orig: Material, pintura_id: String, campo: String) -> Material:
	var chave := "%d|%s|%s" % [orig.get_instance_id(), pintura_id, campo]
	if _cache_mats.has(chave):
		return _cache_mats[chave]
	var p: Dictionary = PINTURAS[pintura_id]
	var cores: Array = p["cores"]
	var m: Material = orig.duplicate()
	if m is ShaderMaterial:
		var sm := m as ShaderMaterial
		match campo:
			"casco":
				sm.set_shader_parameter("cor", cores[0])
			"escuro":
				sm.set_shader_parameter("cor", cores[1])
			"acento":
				sm.set_shader_parameter("cor", cores[2])
		var params: Dictionary = p.get(campo, {})
		for k in params:
			sm.set_shader_parameter(k, params[k])
	elif m is StandardMaterial3D:
		var std := m as StandardMaterial3D
		match campo:
			"casco":
				std.albedo_color = cores[0]
			"escuro":
				std.albedo_color = cores[1]
			"acento":
				std.albedo_color = cores[2]
				std.emission = (cores[2] as Color) * 0.6
	_cache_mats[chave] = m
	return m


static func _mats_chama(cor: Color) -> Array:
	var chave := "chama|" + cor.to_html()
	if _cache_mats.has(chave):
		return _cache_mats[chave]
	var r: Array = []
	for par in [[Color(cor.r, cor.g, cor.b, 0.7), 1.6], [Color(cor.lerp(Color.WHITE, 0.6), 0.9), 2.2]]:
		var c: Color = par[0]
		var en: float = par[1]
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.albedo_color = Color(c.r * en, c.g * en, c.b * en, c.a)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.disable_receive_shadows = true
		r.append(m)
	_cache_mats[chave] = r
	return r


# -----------------------------------------------------------------------------
#  SAQUE nas fases (só no Modo História)
# -----------------------------------------------------------------------------
static func _sorteio() -> RandomNumberGenerator:
	if not _rng_pronto:
		_rng_pronto = true
		_rng.randomize()
	return _rng


static func _fase_valida(fase: FaseBase) -> bool:
	return fase != null and is_instance_valid(fase) and fase.is_inside_tree() and fase.get("arcade") == null


## Fragmento sorteado para um abate nesta fase.
static func _fragmento_sorteado(fase: FaseBase) -> String:
	var r := _sorteio()
	var id := fase.id_fase
	var mundo := str(FRAGMENTO_DA_FASE.get(id, "sucata"))
	if Game.args.has("fragmento"):
		return str(Game.args["fragmento"])
	var ato2 := GameData.ORDEM.find(id) > GameData.ORDEM.find("ferrum")
	var x := r.randf()
	if ato2 and x < 0.22:
		return "armada"
	if id.begins_with("rota_"):
		return mundo if x < 0.45 else "sucata"
	return mundo if x < 0.72 else "sucata"


## Inimigo abatido: chance de chip de estelares proporcional aos pontos e,
## mais raro, um fragmento do mundo da fase.
static func soltar_saque(fase: FaseBase, pos: Vector3, pontos: int) -> void:
	if not _fase_valida(fase):
		return
	var r := _sorteio()
	var cfg := _config_fase(fase)
	var chance := clampf(0.22 + pontos / 1500.0, 0.25, 0.6)
	if Game.args.has("saque_farto"):
		chance = 1.0
	if r.randf() < chance:
		var valor := maxi(5, int(round(pontos / 60.0)) * 5)
		_criar(fase, pos, "estelar", "", valor, _impulso(r, 5.0))
	var chance_frag := (0.045 + pontos / 9000.0) * float(cfg["sorte_fragmento"])
	if Game.args.has("saque_farto"):
		chance_frag = 0.5
	if r.randf() < chance_frag:
		_criar(fase, pos, "fragmento", _fragmento_sorteado(fase), 1, _impulso(r, 4.0))


## Cápsula-prisão aberta: alguns chips e talvez um fragmento (radar: dobro).
static func saque_capsula(fase: FaseBase, pos: Vector3) -> void:
	if not _fase_valida(fase):
		return
	var r := _sorteio()
	var radar := bool(_config_fase(fase)["radar"])
	for i in (4 if radar else 2):
		_criar(fase, pos, "estelar", "", 15, _impulso(r, 7.0))
	if radar or r.randf() < 0.35:
		_criar(fase, pos, "fragmento", str(FRAGMENTO_DA_FASE.get(fase.id_fase, "sucata")), 1, _impulso(r, 5.0))


## Chefe derrotado: chuva de estelares que voa até a nave, um Núcleo de Tirano,
## fragmentos do mundo e — só na primeira vitória — a relíquia do chefe.
static func saque_chefe(fase: FaseBase) -> void:
	if not _fase_valida(fase):
		return
	var r := _sorteio()
	var centro := fase.trilho.position + Vector3(0, 0, -60)
	if fase.chefe != null and is_instance_valid(fase.chefe):
		centro = fase.chefe.global_position
	var idx := maxi(GameData.ORDEM.find(fase.id_fase), 0)
	var total := 450 + idx * 60
	var n := 24
	for i in n:
		var p := centro + Vector3(r.randf_range(-9, 9), r.randf_range(-6, 6), r.randf_range(-6, 6))
		var s := _criar(fase, p, "estelar", "", int(total / n), _impulso(r, 16.0), true)
		s.espera = 0.35 + i * 0.05
	_criar(fase, centro, "fragmento", "nucleo", 1, _impulso(r, 8.0), true).espera = 0.9
	var mundo := str(FRAGMENTO_DA_FASE.get(fase.id_fase, "sucata"))
	_criar(fase, centro, "fragmento", mundo, 2, _impulso(r, 10.0), true).espera = 1.1
	if GameData.ORDEM.find(fase.id_fase) > GameData.ORDEM.find("ferrum"):
		_criar(fase, centro, "fragmento", "armada", 2, _impulso(r, 10.0), true).espera = 1.2
	var rel := "rel_" + fase.id_fase
	if FRAGMENTOS.has(rel) and fragmentos(rel) == 0 and not _registro(fase)["fragmentos"].has(rel):
		var s := _criar(fase, centro, "fragmento", rel, 1, Vector3(0, 6, 0), true)
		s.espera = 1.5
		_registro(fase)["reliquia"] = rel


static func _impulso(r: RandomNumberGenerator, forca: float) -> Vector3:
	return Vector3(r.randf_range(-1, 1), r.randf_range(-0.6, 1.0), r.randf_range(-1, 1)).normalized() * forca * r.randf_range(0.5, 1.0)


static func _criar(fase: FaseBase, pos: Vector3, tipo: String, id: String, valor: int, impulso: Vector3, automatico: bool = false) -> Saque:
	var s := Saque.new()
	s.fase = fase
	s.tipo = tipo
	s.id = id
	s.valor = valor
	s.vel = impulso
	s.automatico = automatico
	s.ima = float(_config_fase(fase)["ima_raio"])
	s.position = pos
	fase.add_child(s)
	return s


## Configuração da nave guardada na fase (evita recalcular a cada abate).
static func _config_fase(fase: FaseBase) -> Dictionary:
	if not fase.has_meta("inv_cfg"):
		fase.set_meta("inv_cfg", config_nave())
	return fase.get_meta("inv_cfg")


## Registro do que foi coletado na fase atual.
static func _registro(fase: FaseBase) -> Dictionary:
	if not fase.has_meta("saque_reg"):
		fase.set_meta("saque_reg", {"estelares": 0, "fragmentos": {}, "reliquia": ""})
		# o que foi coletado é gravado quando a fase sai da tela (vitória, derrota, menu)
		fase.tree_exiting.connect(salvar)
	return fase.get_meta("saque_reg")


## Chamado por Saque.coletar: credita no inventário (sem gravar no disco a cada chip).
static func registrar_coleta(fase: FaseBase, tipo: String, id: String, n: int) -> void:
	var reg := _registro(fase)
	if tipo == "estelar":
		adicionar_estelares(n, false)
		reg["estelares"] = int(reg["estelares"]) + n
	else:
		adicionar_fragmento(id, n, false)
		var f: Dictionary = reg["fragmentos"]
		f[id] = int(f.get(id, 0)) + n


## Resumo para a tela de resultado. Recolhe antes o saque do chefe que ainda
## estiver voando até a nave.
static func resumo_fase(fase: FaseBase) -> Dictionary:
	if fase.is_inside_tree():
		for s in fase.get_tree().get_nodes_in_group("saque_auto"):
			if is_instance_valid(s) and not (s as Saque).coletado:
				(s as Saque).coletar(null)
	var reg := _registro(fase)
	salvar()
	return reg


## "3 Pérola Abissal  •  1 Núcleo de Tirano"
static func texto_fragmentos(f: Dictionary) -> String:
	var partes: PackedStringArray = []
	for id in f:
		partes.append("%d %s" % [int(f[id]), nome_fragmento(str(id))])
	return "  •  ".join(partes)


# =============================================================================
#  Ícone vetorial de estelar/fragmento para a interface (nítido em qualquer
#  resolução): Inventario.Icone.new("estelar") ou Icone.new("perola").
# =============================================================================
class Icone extends Control:
	var id := "estelar"
	var tamanho := 26.0

	func _init(_id: String = "estelar", _tamanho: float = 26.0) -> void:
		id = _id
		tamanho = _tamanho
		custom_minimum_size = Vector2(_tamanho, _tamanho)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func definir(_id: String) -> void:
		id = _id
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.46
		if id == "estelar" or id == "est":
			_hexagono(c, r, Color(1.0, 0.78, 0.3), Color(0.55, 0.36, 0.08))
			return
		var cor: Color = Inventario.cor_fragmento(id)
		var forma := str(Inventario.FRAGMENTOS.get(id, {}).get("forma", "cristal"))
		match forma:
			"lasca":
				var pts := PackedVector2Array([c + Vector2(-0.85, 0.2) * r, c + Vector2(-0.35, -0.8) * r, c + Vector2(0.55, -0.6) * r,
					c + Vector2(0.9, 0.15) * r, c + Vector2(0.3, 0.85) * r, c + Vector2(-0.5, 0.7) * r])
				draw_colored_polygon(pts, cor.darkened(0.35))
				draw_colored_polygon(PackedVector2Array([pts[0], pts[1], pts[2], c + Vector2(0.05, 0.05) * r]), cor)
				draw_polyline(pts + PackedVector2Array([pts[0]]), cor.lightened(0.4), 1.2, true)
			"nucleo":
				var pts := PackedVector2Array([c + Vector2(0, -1) * r, c + Vector2(0.62, 0) * r, c + Vector2(0, 1) * r, c + Vector2(-0.62, 0) * r])
				draw_colored_polygon(pts, cor.darkened(0.3))
				draw_colored_polygon(PackedVector2Array([pts[0], pts[1], c]), cor.lightened(0.25))
				draw_colored_polygon(PackedVector2Array([pts[3], pts[0], c]), cor)
				draw_line(c + Vector2(-0.8, 0) * r, c + Vector2(0.8, 0) * r, Color(1.0, 0.8, 0.35), 2.0, true)
				draw_polyline(pts + PackedVector2Array([pts[0]]), Color(1.0, 0.82, 0.4), 1.4, true)
			_:
				var pts := PackedVector2Array([c + Vector2(0, -1) * r, c + Vector2(0.45, -0.45) * r, c + Vector2(0.45, 0.55) * r,
					c + Vector2(0, 1) * r, c + Vector2(-0.45, 0.55) * r, c + Vector2(-0.45, -0.45) * r])
				draw_colored_polygon(pts, cor.darkened(0.35))
				draw_colored_polygon(PackedVector2Array([pts[0], pts[1], pts[2], pts[3]]), cor.lightened(0.15))
				draw_colored_polygon(PackedVector2Array([pts[0], c + Vector2(0.12, -0.2) * r, pts[3], pts[4], pts[5]]), cor.darkened(0.1))
				draw_polyline(pts + PackedVector2Array([pts[0]]), cor.lightened(0.5), 1.2, true)

	func _hexagono(c: Vector2, r: float, cor: Color, escuro: Color) -> void:
		var ext := PackedVector2Array()
		var inn := PackedVector2Array()
		for i in 6:
			var a := deg_to_rad(60.0 * i + 30.0)
			ext.append(c + Vector2(cos(a), sin(a)) * r)
			inn.append(c + Vector2(cos(a), sin(a)) * r * 0.62)
		draw_colored_polygon(ext, escuro)
		# metade de cima mais clara: lê como um chip chanfrado
		draw_colored_polygon(PackedVector2Array([ext[3], ext[4], ext[5], ext[0]]), cor)
		draw_colored_polygon(inn, cor.darkened(0.15))
		draw_polyline(inn + PackedVector2Array([inn[0]]), escuro, 1.5, true)
		draw_polyline(ext + PackedVector2Array([ext[0]]), cor.lightened(0.35), 1.2, true)
		draw_line(c + Vector2(-0.22, -0.22) * r, c + Vector2(0.22, 0.22) * r, escuro, 2.0, true)
		draw_line(c + Vector2(-0.22, 0.22) * r, c + Vector2(0.22, -0.22) * r, escuro, 2.0, true)
