# GALÁXIA X

Jogo de naves em 3D, de tiro sobre trilho, feito no **Godot 4.6** (Vulkan Forward+, com OpenGL de reserva). Foi pensado para fliperama: tela cheia, controle por joystick, vozes e trilha próprias, tudo em português do Brasil.

Você é piloto da **TEG — Tropa de Exploração Galáctica**. Cada planeta é dominado por um imperador tirano. A missão é atravessar as defesas, libertar o povo preso e derrubar o chefe.

- **Ato I:** os planetas da periferia.
- **Ato II:** a Estação Aurora é atacada e surgem os Imperadores Supremos.
- **Ato III:** a travessia do Portal Antigo até a Galáxia X e o Mundo-Trono, Zênite.

## Modos

- **Modo História**
  - Escolha o protagonista (homem ou mulher) e diga seu nome.
  - Há cinemáticas, transmissões com retratos ao vivo e vozes.
  - É ele que libera o Modo Arcade e o Hangar.
- **Modo Arcade**: partidas rápidas de acertar alvos em velocidade, no espaço e nos planetas, com placar.
- **Modo Aventura**: o simulador da TEG.
  - Tudo vem liberado: o mapa inteiro e todas as peças do hangar.
  - Há incursões livres nos planetas, sem missão nem chefe, só o cenário com a vida dele.
  - A nave nunca é perdida.
- **Hangar**: personalize a nave (pinturas, armas, módulos) com estelares e fragmentos.

## Planetas e rotas

| Planeta | Tema | Chefe |
|---|---|---|
| Nerídia | mar aberto e abismo | Talassor, o Rei dos Mares |
| Verdânia | selva | Vespa-Rainha Colossal |
| Ferrum | cidade-fábrica dos robôs | O Grande Soldador |
| Ígnea | vulcões | Ignar, o Senhor das Brasas |
| Glacialis | gelo | Bórea, a Serpente do Inverno |
| Arenária | deserto | Kheprax, o Escaravelho-Rei |
| Cristalis | cristal | O Arquiteto |
| Zênite | o Mundo-Trono | Os Imperadores Supremos |

Entre os planetas há rotas espaciais, cada uma com o seu chefe:
- Cinturão de Ferro
- Nebulosa Carmesim
- Corredor das Cinzas
- Corredor Gelado
- Tempestade Solar
- Fenda Prismática
- Portal Antigo

Cada planeta tem a sua própria vida selvagem:
- baleias ciborgues e lulas colossais em Nerídia;
- manadas, predadores e voadores nos outros mundos.

Os bichos reagem à nave e levam tiro, mas não contam como inimigos. Abatê-los dá só pontos de bônus.

## Como jogar

1. Baixe o Godot 4.6 (a versão padrão, não a .NET) em https://godotengine.org/download
2. Abra o Godot e clique em **Importar**. Escolha o arquivo `project.godot` desta pasta e depois **Importar e Editar**.
   A primeira importação demora por causa das esculturas em alta resolução.
3. Aperte **F5**, ou o botão ▶, para jogar.

### Controles

| Ação | Joystick | Teclado |
|---|---|---|
| Mover | analógico esquerdo / direcional | WASD / setas |
| Atirar | A | Espaço / J / clique esquerdo |
| Bomba | B | B / K / clique direito |
| Girar (rebate tiros) | LB / RB | Q / E |
| Turbo / freio | RT / LT | Shift / Ctrl |
| Interagir / pousar | Y | F / Enter |
| Próximo alvo (mapa) | X | Tab |
| Piloto automático (mapa) | R3 | R |
| Câmera (cabine / externa) | Back | V |
| Nomes no mapa (automático, todos, só o alvo, desligados) | L3 | N |
| Pausa | Start | Esc / P |
| Ficha (modo fliperama) | Guide | 5 / Insert |
| Tela cheia | — | F11 |

A câmera de cabine é a padrão. Depois do ataque à Estação Aurora, o Modo História entrega a **X-2 Harpia**: um caça pesado, com mais escudo e mais poder de fogo e um pouco menos de agilidade. Ela tem cabine própria, com outro vidro, outros painéis e outro campo de visão. A troca entre a X-1 e a Harpia fica na aba NAVE do hangar. No Modo Aventura, as duas naves estão sempre liberadas.

### Atalhos de teste (linha de comando)

```
godot --path . -- --fase=neridia                                 # entra direto numa fase
godot --path . -- --fase=neridia --distancia=4200 --invencivel   # direto no chefe
godot --path . -- --fase=verdania --camera=externa               # câmera externa
godot --path . -- --fase=ignea --auto --invencivel               # a nave voa e atira sozinha
godot --path . -- --navegacao=neridia --nomes=1                  # mapa com todos os nomes
godot --path . -- --fase=ferrum --nave=harpia                    # força a nave (x1 ou harpia)
godot --path . -- --cinematica=ataque                            # a queda da Aurora e a entrega da Harpia
godot --path . -- --explorar=arenaria                            # incursão livre (Aventura)
godot --path . -- --arcade=cristalis                             # partida do Arcade
godot --path . -- --aventura | --hangar | --titulo | --prologo
godot --path . -- --fase=verdania --sem_fauna                    # sem a vida selvagem
```

Ids das fases:
- **Planetas:** `neridia`, `verdania`, `ferrum`, `ignea`, `glacialis`, `arenaria`, `cristalis`, `zenite`.
- **Rotas:** `rota_cinturao`, `rota_nebulosa`, `rota_cinzas`, `rota_glacial`, `rota_deserto`, `rota_cristal`, `rota_portal`.

## Estrutura

- `scripts/`: todo o jogo em GDScript, sem cenas `.tscn`.
  - `game.gd`: autoload, controles, salvamento e troca de telas.
  - `fase_base.gd`, `fase_*.gd`: o trilho e cada fase.
  - `navegacao.gd`: o mapa espacial.
  - `modo_aventura.gd`: o simulador.
  - `prologo.gd`: as cinemáticas.
  - `cabine.gd`: o interior da nave, com um perfil por nave (posição dos olhos, campo de visão, área livre do vidro).
  - `fauna_*.gd`: a vida selvagem de cada planeta.
  - `modelos*.gd`: a montagem dos modelos esculpidos.
  - `chefe.gd`: animação e combate dos chefes.
  - `retrato.gd`, `modelos_povos.gd`: os rostos ao vivo nas transmissões.
  - `voz.gd`: as falas gravadas, com a boca dos retratos seguindo a voz.
- `modelos3d/`: as esculturas em `.glb` (naves, chefes, fauna, cenários).
- `audio/`: trilha, efeitos, falas (`audio/vozes/`) e vozes da fauna (`audio/fauna/`).
- `ferramentas/`: fica fora do jogo, pelo `.gdignore`.
  - `esculpir/`: o escultor por campos de distância (SDF) que gera os `.glb`.
  - `som/`: gera os sons da fauna.
  - `voz/`: extrai as falas e gera as vozes.

### Regerar as esculturas

Requer Python 3 com `numpy scipy scikit-image trimesh pyfqmr numba`:

```
cd ferramentas/esculpir
python talassor.py            # alta resolução (cerca de 2 min)
python talassor.py --rapido   # prévia rápida
python talassor.py --so=capa  # refaz só uma peça (as outras vêm do cache)
```

Os outros escultores funcionam do mesmo jeito: `naves.py`, `harpia.py`, `mar.py`, `fauna_selva.py`, `fauna_fogo_gelo.py`, `fauna_areia_cristal.py`, `fauna_ferrum.py`…
