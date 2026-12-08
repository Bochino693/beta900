# GALÁXIA X

Jogo de naves em 3D feito no **Godot 4.6** (Vulkan Forward+, com OpenGL de reserva), pensado para fliperama: tela cheia e controle por joystick.

O hub é a navegação pelo espaço. Cada planeta é uma fase, e há rotas espaciais entre eles, com buracos negros e itens para escapar deles.
- **Modo História**: fases nos planetas, com robôs, flora e fauna. O chefe de cada planeta é um imperador tirano, e a missão é libertar o povo.
- **Modo Aventura**: o jogador fica dentro da nave, em vista de cabine.

## Como jogar

1. Baixe o Godot 4.6 (versão padrão, não a .NET) em https://godotengine.org/download
2. Abra o Godot, clique em **Importar**, escolha o arquivo `project.godot` desta pasta e depois **Importar e Editar**.
   A primeira importação demora um pouco por causa das esculturas em alta resolução.
3. Aperte **F5**, ou o botão ▶, para jogar.

### Controles

| Ação | Joystick | Teclado |
|---|---|---|
| Mover | analógico esquerdo / direcional | WASD / setas |
| Atirar | A | Espaço / J / clique esquerdo |
| Bomba | B | B / K / clique direito |
| Girar | LB / RB | Q / E |
| Turbo / freio (aventura) | RT / LT | Shift / Ctrl |
| Interagir | Y | F / Enter |
| Próximo alvo | X | Tab |
| Câmera | Back | V |
| Pausa | Start | Esc / P |
| Tela cheia | — | F11 |

### Atalhos de teste (linha de comando)

```
godot --path . -- --fase=neridia            # entra direto na fase do mar
godot --path . -- --fase=neridia --distancia=4200 --invencivel   # direto no chefe
godot --path . -- --vitrine=rei_mar --girar # vitrine do chefe Talassor
```

## Estrutura

- `scripts/`: todo o jogo em GDScript.
  - `game.gd`: autoload, entradas e troca de telas.
  - `fase_*.gd`: as fases.
  - `modelos.gd`: montagem dos modelos.
  - `shaders.gd`: os shaders.
  - `chefe.gd`: animação e combate dos chefes.
- `modelos3d/talassor.glb`: Talassor, o Rei dos Mares (chefe de Nerídia), esculpido em alta resolução (cerca de 2 milhões de triângulos). O Godot gera os níveis de detalhe (LOD) sozinho.
- `ferramentas/esculpir/`: escultor por campos de distância (SDF) que gera os `.glb`. Fica fora do jogo, por causa do `.gdignore`.

### Regerar a escultura

Requer Python 3 com `numpy scipy scikit-image trimesh pyfqmr numba`:

```
cd ferramentas/esculpir
python talassor.py            # alta resolução (cerca de 2 min)
python talassor.py --rapido   # prévia rápida
python talassor.py --so=capa  # refaz só uma peça (as outras vêm do cache)
```
