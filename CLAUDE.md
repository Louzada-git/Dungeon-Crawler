# Fundo: guia para o Claude Code

Dungeon crawler em Godot 4.7.2, só single player, para Windows e Linux. O jogador desce um labirinto gerado por semente, luta com hitbox de verdade e sobe proficiências usando as armas. O visual é de PlayStation 1.

Este arquivo tem o que precisa saber antes de mexer. Escrito em 24/12/2026, revisto em 25/12/2026.

## Antes de tudo

- **O trabalho está no branch `reforma`.** A `main` ainda tem o jogo antigo (Dungepm). Só junte `reforma` na `main` se o dono pedir.
- **O jogo é a pasta `jogo/`.** Os comandos deste guia rodam de dentro dela.
- **Leia só o que for usar:**

| Arquivo | Quando ler |
|---|---|
| `jogo/ARQUITETURA.md` | Antes de mexer em código. Diz o que cada script faz. |
| `jogo/BALANCO.md` | Antes de mudar dano, tempo ou fôlego. |
| Campo `_sobre` de cada JSON em `jogo/data/` | Antes de editar aquele JSON. Explica todos os campos. |
| `jogo/ASSETS.md` | Antes de trocar arte ou fonte. Tem origem e licença. |
| `ESCOPO_V1.md` | O que o dono já decidiu para a versão 1.0. |
| `PLANO_100_ETAPAS.md`, `VISAO_JOGO.md` | Planos de outubro. Servem de contexto. |
| `PLANEJAMENTO_JOGO.md`, `INVENTARIO_PROTOTIPO.md`, `outputs/VERIFICACAO.md` | Histórico. Não use para decidir nada. |

Se um documento disser uma coisa e o código outra, vale o código. O `ARQUITETURA.md` ainda tem partes de outubro, então confira.

## O que o dono quer

Pedidos dele, valem para qualquer mudança:

- **Golpe acerta por hitbox.** Só leva dano quem a arma, a garra ou o corpo encosta, na hora em que encosta. Nada de área, raio ou cone. As exceções são explosão, fogo no chão e a onda dos chefes.
- **Combate fluido.** Golpes emendam em sequência, a esquiva corta a recuperação e o clique adiantado conta.
- **Sem câmera lenta.** Não congele nem atrase o tempo quando um golpe acerta. Não mexa em `Engine.time_scale`.
- **Sombra pequena e fixa.** Cada corpo usa a `BlobShadow`. Personagem e monstro não projetam sombra das luzes, porque o lampião anda com o herói e a sombra crescia a cada passo.
- **Interface e textos sem "cara de IA".** Veja as duas seções abaixo.
- **Modelos e texturas caprichados.** Ele pediu isso mais de uma vez.
- **Tudo funciona no controle.** Janela, botão ou dica nova tem que funcionar sem mouse. Veja a seção Controle.
- **Um commit por leva de mudanças.** Ele não quer mais um commit por arquivo. Mensagem em inglês, no jeito do repositório: `Update combat.gd: No slow motion`, `Create CLAUDE.md: Guide for Claude Code`.
- **Oito armas básicas:** espada, rapieira, adagas (par), martelo, machado, lança, foice e arco. Só elas aparecem na criação; de arma comum, o mercador só vende essas. As outras vêm de baú e de inimigo e treinam a proficiência da básica mais parecida, sem subcategoria.
- **Raridades:** dez armas especiais (`especial` em `itens.json`) e as relíquias vêm do mercador, de baú e de monstro. Os números ficam em `saque.json` (`mais`, `monstros`) e em `loja.json` (`raros`).

Decisões dele que estão no `ESCOPO_V1.md`: sempre single player; ao morrer, recomeça do zero na mesma semente, mas o mapa explorado e a montagem das habilidades ficam; habilidades são só físicas por enquanto, a magia vem depois.

O Claude decidiu, quando ele deu liberdade total: o nome Fundo (provisório), os nove andares, as três regiões, os chefes, as relíquias e os dois finais. Dá para mudar se ele quiser.

### Interface

- Material: placa de pedra com cantoneira de ferro, em pixel. As peças saem de `arte/fontes/gerar_ui.py`, e o tema fica em `scripts/ui/ui_style.gd`.
- Letras: `FundoGotica` só em nome de chefe e de região, `Jacquard24` só no título, `Grenze` em todo o resto. Todo tamanho de fonte passa por `UiStyle.fs()`.
- A tela mostra só o que está em uso. Vida, fôlego e arma ficam embaixo à esquerda, itens e habilidades embaixo à direita, chefe em cima. As janelas abrem por tecla.
- Estados ("Sangrando", "Com fome") aparecem escritos, sem ícone colorido.
- Evite: caixa preta de borda fina, dourado sobre preto, fonte Inter, texto em MAIÚSCULAS espaçadas, pontinho (·) separando coisas, cartão colorido, barra de botões na lateral.
- O desenho é para 1440×900 e se ajusta a outras telas em `ui.gd` (`_place` e `_fit`). Uma peça nova que precise ficar presa a um canto entra ali.

### Controle

- `systems/gamepad.gd` joga, `ui/ui_pad_nav.gd` anda pelas janelas. O navegador acha sozinho todo `Button` e `UiItemRow` de uma janela. Janela nova só precisa entrar em `ui.pad_scope()`.
- Outro tipo de coisa clicável precisa ser acrescentado em `UiPadNav._collect`.
- Texto que cita tecla usa `game.gamepad.say("E", "x")`, que devolve o nome certo para o que está em uso. O que é desenhado uma vez só entra em `ui.on_device_changed()`.
- `tests/controle_test.gd` confere que o direcional chega em cada opção de cada janela.

### Textos

- **O dono reescreveu os textos em 25/12/2026.** Não troque os dele por outros. Texto novo de item ele prefere escrever.
- **As descrições dos itens são a fala do personagem**, não a ficha técnica: ele lembra da Luen, do sobrinho do bodoque, do irmão e de um pirata. Pode ter piada e palavrão. "Um poste afiado?"
- **A história é sempre a mesma.** O que muda a cada morte é a progressão, onde ele está e a forma da dungeon, como num multiverso. Por isso quem fala nos itens é sempre o mesmo homem.
- O número e o efeito ficam nas linhas da ficha (`ui/ui_item_tooltip.gd`). O efeito das armas únicas sai de `Uniques.lines`.
- Botão, ficha e aviso: português do Brasil, curto e direto. "Vazio", "Interagir", "Parry / bloquear".
- **Não ponha de volta o que ele apagou:** dicas de como jogar, avisos de combate ("Aparou!", "Sem fôlego"), objetivos na tela, nomes de sala, textos de lápide e o texto do final.
- Três monstros se chamam Esqueleto e a relíquia se chama Cryyper de propósito.
- Sem frase de efeito no fim, sem "não é X, é Y", sem travessão e sem poesia.
- Confira no JSON se o texto diz a verdade sobre os números.
- Nomes e descrições de item e monstro ficam em `data/textos.csv`. Relíquias, habilidades e proficiências ficam nos JSON. Avisos e botões ainda estão no código.

## Rodar

O dono usa Nobara Linux e tem a Godot pela Steam. Se `godot` não existir no terminal, procure o executável em `~/.local/share/Steam/steamapps/common/Godot Engine/`.

```bash
cd jogo
godot --headless --path . --import    # na primeira vez e depois de trocar assets, fontes ou o CSV
godot --path .                        # joga
```

F3 dentro do jogo mostra as hitboxes. `-- --seed=77` escolhe a semente.

## Testar

Rode tudo antes de cada commit. Na última vez, todos passaram sem falha:

```bash
godot --headless --path . -- --test                                                                # 1074 checagens
godot --headless --path . -- --test-labirinto --seed=777                                           # 64
godot --headless --fixed-fps 60 --path . -s res://tests/descida_test.gd -- --seed=777              # 112
godot --headless --fixed-fps 60 --path . -s res://tests/monstros_test.gd                           # 361
godot --headless --fixed-fps 60 --path . -s res://tests/hitbox_test.gd                             # 40
godot --headless --fixed-fps 60 --path . -s res://tests/tecnicas_test.gd -- --integrado            # 90
godot --headless --path . -s res://tests/fluidez_test.gd                                           # 83
godot --headless --fixed-fps 60 --path . -s res://tests/controle_test.gd -- --seed=777             # 94
```

Procure `RESULT`, `TEST FAIL` e `SCRIPT ERROR` na saída. O `fluidez_test` escreve em português: `falhas` e `FALHA`. Erro de script não derruba o teste sozinho. Alguns testes comparam frases, então mudar um texto pode pedir mudança no teste.

Ferramentas que ajudam:

- `tests/partida_bot.gd -- --seed=5`: um robô joga os nove andares procurando trava. Não mede dificuldade.
- `tests/bot_sim.gd -- --seed=5`: um lutador contra cada monstro, para medir dificuldade.
- `tests/telas_capture.gd -- --seed=77 --only=hud,mochila`: foto de cada tela, em `work/telas/`. Sem `--only`, faz todas.
- `tests/perto_capture.gd` e `tests/hitbox_capture.gd`: modelos de perto e cápsulas dos golpes.

Mexeu em algo que se vê, tire a foto e olhe. As capturas precisam de tela: rode com `--rendering-driver opengl3`, ou com `xvfb-run` se não houver monitor.

## Onde mexer

Todo sistema recebe `game: DungeonGame`, que é o `main.gd`. Os números ficam em `jogo/data/`, então muita coisa muda sem tocar em código.

| Quero mudar | Arquivos |
|---|---|
| Arma, armadura, item | `data/itens.json`, texto em `data/textos.csv` |
| Monstro, chefe, golpes deles | `data/inimigos.json`, `scripts/enemy.gd`, `systems/monster_moves.gd`, `systems/boss_moves.gd` |
| Andares, regiões, cores, quem aparece onde | `data/regioes.json`, `systems/regions.gd` |
| Forma das salas, armadilhas, emboscadas | `systems/labyrinth_generator.gd`, `systems/encounters.gd` |
| Golpe do jogador | `scripts/player.gd`, `systems/combat.gd`, `systems/swing.gd`, `systems/hitbox.gd`, `systems/combo.gd` |
| Armas em par (golpe da mão esquerda) | `duplas` em `data/itens.json`, `systems/mirror_anim.gd` |
| Pose, corda e flecha do arco na mão | `systems/archer.gd` (só visual) |
| Habilidades e objetos | `data/tecnicas.json`, `systems/techniques.gd`, `systems/technique_moves.gd` |
| Relíquias | `data/reliquias.json`, `systems/relics.gd` |
| Proficiências e fôlego | `data/proficiencias.json`, `scripts/character_sheet.gd` |
| Loja e saque | `data/loja.json`, `data/saque.json` |
| Interface | `scripts/ui.gd`, `scripts/ui/` |
| Controle | `systems/gamepad.gd`, `ui/ui_pad_nav.gd`, `ui/ui_pad_glyph.gd` |
| Luz, neblina, montagem do cenário | `scripts/world_builder.gd` |
| Filtro de PS1 | `systems/psx_filter.gd` |
| Sangue, faísca, fumaça | `systems/vfx.gd`, `data/efeitos.json` |
| Save | `systems/save_system.gd` (`VERSION` está em 4) |

Alguns ids não batem com o nome que aparece no jogo:

- **Monstros:** `corrompido` é o Afogado, `espreitador` o Carniçal, `brutamontes` o Inchado, `guardiao` o Carcereiro, `chefe` o Sargento, `mimico` o Baú faminto, `caranguejo` o Funsca, `carpideira` o Ohrtis, `abade` o BleuBlou, `brasa` o Brasas. `ossada`, `arqueiro` e `cavaleiro` são todos Esqueleto.
- **Armas:** `sword` é a Espada de soldado, `spear` a Lança de guarda, `espada_guarda` a Espada de oficial, `katana` o Sabre, `martelo` a Marreta, `lanca_longa` o Pique, `martelo_fornalha` o Martelo do Ferreiro, `malho_capataz` o Malho do Sargento, `montante_abade` o Montante do BleuBlou.
- **Itens:** `unguento` é a Pomada, `gibao` o Saco de batata, `couro` a Armadura de couro, `couro_fervido` a Armadura de couro sob medida.

Conteúdo atual: 89 itens (45 armas e 10 armaduras), 23 monstros contando os chefes, 27 habilidades, 27 objetos, 30 relíquias.

| Região | Andares | Guardas |
|---|---|---|
| As Cisternas | 1 a 3 | Carcereiro-mor (1 e 2), Sargento (3) |
| O Ossário | 4 a 6 | BleuBlou (4 e 5), Prioresa dos Ossos (6) |
| As Fornalhas | 7 a 9 | Fundidor (7 e 8), O Forneiro (9) |

Depois do 9 vem o "modo infinito", que repete as regiões com andares cada vez maiores.

## Cuidados

Problemas que já aconteceram:

- **Trocou modelo, pega ou animação de golpe:** rode `tools/medir_alcance.gd`. O `range` das armas é medido do modelo.
- **Tirou um item do jogo:** ponha o id em `Items.REMOVED`, senão o save de quem tem o item não abre. No `saque.json`, troque a entrada por outra com o mesmo peso e a mesma quantidade em vez de apagar: cada sorteio move a semente, e um a menos muda todos os labirintos. Pelo mesmo motivo os nomes de sala ainda são sorteados, mesmo sem aparecer.
- **Mudou o formato do save:** suba o `VERSION`. Um save que não abre é guardado à parte, nunca apagado.
- **Efeito com luz ou transparência:** use `fog_disabled` no shader. Sem isso a neblina pinta um quadrado em volta da faísca na terceira pessoa.
- **Muitas luzes juntas:** o renderizador corta as que passam do limite, e o lampião sumia no meio da luta. O limite está em `project.godot`.
- **Textura desenhada à mão na interface:** guarde a referência (`UiStyle.texture` já faz isso). Sem ela a barra sai branca.
- **Arma do jogador e dos monstros:** o golpe segue o relógio do próprio golpe, não o quadro da tela. É isso que faz ele acertar igual em qualquer FPS. Mantenha.
- **Corpos em movimento** usam modo flutuante com a altura travada. No modo de chão o personagem parava de repente ao raspar num batente.
- **JavaScript:** se algum dia entrar no projeto, o dono prefere `let` a `const`. No GDScript, `const` é normal.

## Arte

Quase tudo é gerado por código, em `arte/fontes/`:

- `forja/`: esculpe e pinta monstros, herói, armas, armaduras, itens, móveis, paredes e texturas, e grava `.glb` e `.png` direto em `jogo/assets/`. Cada script tem as instruções no topo. `escultor.py` é a base e `olhar.py` tira foto de um modelo sem abrir a Godot.
- `gerar_audio.py`: todos os sons.
- `gerar_ui.py` e `gerar_letra.py`: a moldura e a letra gótica. O segundo precisa do arquivo da fonte Pirata One, que não está no repositório.
- `jogo/tools/render_icons.gd`: ícones da mochila, tirados dos modelos.

Os scripts usam `numpy`, `scipy`, `Pillow`, `numba`, `scikit-image`, `xatlas` e `fast_simplification`. Alguns antigos pedem o Blender.

## Gerar os executáveis

1. Exporte pelos presets **Linux** e **Windows**. O `export_presets.cfg` aponta para os templates da Steam no computador do dono.
2. Ponha o Linux em `outputs/linux/` e o Windows em `outputs/windows/Fundo.exe`. Essas pastas ficam fora do git.
3. Rode `./empacotar.sh` na raiz. Os pacotes saem em `../entrega`.
4. Copie `Fundo-linux.tar.xz` e `Fundo-windows.zip` para `downloads/`.

Cada par de pacotes soma uns 145 MB e fica para sempre no histórico do git, que já tem perto de 700 MB. Atualize `downloads/` só quando for lançar uma versão, não a cada mudança.

Quando o jogador perceber a mudança, conte no topo de `outputs/LEIA-ME.md`.

### Página de download

O jogo fica numa página do itch.io com senha. `./publicar.sh`, no computador do dono, baixa o que há de novo, gera os executáveis e troca os da página; o link e a senha não mudam. Na primeira vez, `./publicar.sh usuario/fundo`. O nome da página fica guardado em `.itch`, fora do git. Ainda não foi usado com o itch.io de verdade, só com um envio simulado.

## O que ainda não foi conferido

- O controle só foi testado com botões simulados. Ninguém jogou com um de verdade: confira a vibração, a velocidade da câmera e se a marca é reconhecida.
- O executável do Windows foi gerado, mas ninguém abriu.
- Nada foi medido em placa de vídeo de verdade. O limite de luzes subiu para 128 no total e 24 por objeto, então vale olhar o FPS primeiro nos andares grandes.
- O executável do Linux foi aberto só até a tela inicial.
- O Forneiro estava difícil demais: o robô ganhou 1 de 8 lutas com ele a 860 de vida. Baixei para 780 e não medi de novo.

## O que está incompleto

- As relíquias aparecem todas como pedras coloridas. Falta um desenho para cada uma.
- A janela de saúde ainda usa um boneco simples, diferente do resto da tela.
- Avisos e botões estão no código, o que atrapalha traduzir.
- Magia não existe ainda, por decisão do dono.
- `tests/trailer.gd` grava as cenas do trailer, mas a montagem, a trilha e o vídeo pronto não estão no repositório. Para gravar em 1080p, crie um `override.cfg` com `window_width_override=1920` e `window_height_override=1080` em `[display]` (com o prefixo `window/size/`) e apague depois.

O próximo passo quem escolhe é o dono. Pergunte antes de começar algo grande.
