# Arquitetura do projeto Godot

Mapa rápido de onde cada coisa vive. Atualizado em 18/10/2026 (revisão do código: tipos, desempenho dos andares grandes, iluminação, leitura dos dados).

## Reforma de 23/12/2026

O que mudou por cima do que está descrito abaixo:

| Peça | Onde |
| --- | --- |
| Regiões, tamanho dos andares, monstros por andar, guardas, cores | `data/regioes.json`, `systems/regions.gd` |
| Formas das salas, líquidos, armadilhas, emboscadas, arcos | `systems/labyrinth_generator.gd` |
| Relíquias | `data/reliquias.json`, `systems/relics.gd`, `ui/ui_relic_window.gd` |
| Altar, fonte, lápide (só enfeite), relicário | `systems/features.gd` |
| Grades, ondas e luta com o guarda | `systems/encounters.gd` |
| Golpes dos guardas | `systems/boss_moves.gd`; a lista de cada um está em `golpes`, no `inimigos.json` |
| Tiros, onda, círculos de perigo e fogo no chão | `systems/enemy_shot.gd`, `systems/danger.gd` |
| Água, ossos e lava | `systems/liquids.gd` |
| Peças que quebram | `systems/breakables.gd` |
| Bichos sem esqueleto | `systems/creature_visual.gd` |
| Modelos e texturas das regiões | `assets/regioes/`, gerados por `../arte/fontes/forja/` |

- **Andares:** 9, 11, 13, 12, 14, 16, 14, 16 e 18 salas; depois do final, 24, 40, 60, 100, 200, 400 e daí dobra.
- **Força por andar:** +12% de vida e +5,5% de dano.
- **Save versão 4:** guarda também relíquias, preço pago nos altares e `marks` (o que já foi usado ou quebrado no andar). O save anterior fica como `.anterior`; um save que não abre vira `.recusado` e nunca apaga o mapa conhecido.

## Dados (`data/`)

| Arquivo | Conteúdo |
| --- | --- |
| `itens.json` | Catálogo de itens (92): categoria, peso, `valor` em vinténs, modelo, números de combate e efeitos de consumo. `name`/`description` são chaves de texto. |
| `inimigos.json` | Tipos de monstro: vida, dano, preparo do golpe, velocidade, recuo, escala, modelo, espólio, `firmeza` (tempo sem poder ser atordoado de novo depois de um atordoamento), `reach` (a que distância decide atacar) e `lunge` (quanto se joga para a frente com a garra). |
| `mundos/cisternas.json` | Descrição do mundo atual: salas, corredores, bloqueios, mobília, recipientes, monstros, início e abrigo. Cada recipiente e monstro tem `id` fixo. |
| `textos.csv` | Textos de conteúdo por chave (coluna `pt_BR`). Outro idioma = nova coluna. |
| `saque.json` | Tabelas de saque por tipo de sala: `[item, peso, mínimo, máximo, andar mínimo]`. `mais` são sorteios à parte (achados, armas, especiais, relíquias) e `monstros` a chance de cada tabela por porte do monstro (`systems/drops.gd`). |
| `salas.json` | Nomes de sala por tipo, com gênero, e complementos. |
| `tecnicas.json` | Habilidades e objetos: efeitos, requisitos por proficiência, cópias, slots, recarga e barra. |
| `efeitos.json` | Efeitos visuais: folha, tamanho, velocidade, cor, brilho, mistura aditiva, se fica em pé, se repete, se sobe e se desvanece. |
| `loja.json` | Mercador: itens que ele sempre traz, sorteios por andar, alta do preço por andar (`compra`) e quanto paga do valor (`venda`). |
| `animacoes.json` | Momento do impacto de cada golpe, em fração da animação, por modelo. Gerado por `../arte/fontes/personagem_psx/personagens.gd`. |
| `proficiencias.json` | Grupos, ramos de proficiência (raízes e especializações), curva, efeitos por nível, perfil dos punhos e migração de nomes; as armas e armaduras indicam o caminho que treinam. |

A descrição do mundo é a fronteira do labirinto procedural: `systems/labyrinth_generator.gd` produz esse formato a partir de (semente, andar). O mundo fixo `cisternas.json` continua existindo só para a suíte de testes.

Todos esses arquivos são lidos por `DataFile.read` (`data_file.gd`): arquivo ausente ou JSON quebrado aparece no console com a linha e a mensagem do erro, em vez de deixar o catálogo vazio em silêncio. Os saves (`user://`) têm leitura e validação próprias em `SaveSystem`.

## Labirinto

- **Andares:** 10, 20, 40, 60, 100, 200, 400 salas e depois dobra. A ligação das salas (árvore de Prim mais alguns atalhos) é O(n²) desde 18/10/2026: o 7º andar sai em menos de 1 s (eram 23 s) e o 8º em pouco mais de 1 s. Ela resolve empates do jeito da versão antiga, então cada semente continua com o mesmo labirinto (o teste do labirinto confere as impressões digitais de cinco andares). Um andar gerado fica guardado na sessão (`main.floor_descriptions`) e não é gerado de novo ao voltar. Sala 0 é a entrada (abrigo no 1º andar, subida nos outros), com o mercador; a sala mais distante é a do chefe (o capataz), com o relicário (saque) e a descida.
- **Tipos de sala:** combate, suprimentos, tesouro (pontas sem saída), covil (guardião de elite) e chefe.
- **Monstros** (id → nome no jogo): corrompido → Afogado, espreitador → Carniçal (rápido), brutamontes → Inchado (resistente), guardiao → Carcereiro (elite) e chefe → Sargento. Os outros estão no `CLAUDE.md`. Vida +30% e dano +15% por andar. Monstros a mais de 26 m que não estão caçando dormem (`DungeonEnemy.asleep`): somem e param a animação; acordam ao chegar perto, ao levar dano ou ao atacar.
- **Estado por andar:** baús e monstros de cada andar visitado ficam guardados; o mapa explorado é conhecimento e sobrevive à morte (`user://conhecimento.json`).
- **Save versão 2:** semente, andar atual, andares visitados, conhecimento, munição escolhida (`municao`) e o estoque do mercador de cada andar (`loja`). Os selos saíram em 16/10/2026: `Items.REMOVED` e `SaveSystem._drop_removed_items` tiram de saves antigos o que não existe mais.
- **Objetivo do mundo fixo:** o relicário da `camara_guardiao` (`layout.world["guardian"]`, `main.fixed_goal_done`).

## Código (`scripts/`)

| Arquivo | Responsabilidade |
| --- | --- |
| `main.gd` | `DungeonGame`, a raiz do jogo: monta o mundo a partir dos dados, guarda o estado da expedição (`current_floor`, `labyrinth_seed`, `deepest`...) e liga os sistemas. Os outros scripts recebem `game: DungeonGame` tipado, então um nome errado aparece ao abrir o projeto, não no meio do jogo. `interaction()` decide numa função só o que a tecla E faz e o aviso que aparece (`interaction_text()` e `interact()` usam ela). |
| `layout.gd` | Grade de piso, salas, sala segura e navegação, lidas da descrição do mundo. `room_of_cell` diz a sala de cada célula numa consulta (`room_at`, `is_safe`), em vez de percorrer as salas. |
| `world_builder.gd` | Ambiente, pisos, paredes, tochas, fogueira do abrigo, mobília e recipientes em 3D. Chão e paredes vão em lotes (`MultiMeshInstance3D`) por área de `CHUNK` × `CHUNK` células: o renderizador de compatibilidade ilumina cada objeto com um número limitado de luzes (24, em `project.godot`), e com um lote só para o andar inteiro quase nenhuma tocha iluminava. As colisões das paredes são caixas retangulares que juntam células vizinhas (`_wall_colliders`). |
| `data_file.gd` | `DataFile.read`: leitura dos JSON de dados com erro claro. |
| `items.gd`, `enemy_types.gd` | Leitura dos catálogos; textos traduzidos em `Items.info()`. |
| `inventory.gd` | Mochila: pilhas, peso, equipar, transferir. |
| `player.gd`, `enemy.gd` | Personagem e monstros (movimento, golpes, IA). O modelo do personagem é `DungeonPlayer.MODEL`; `MOUNTS` diz em que osso ficam as mãos e o tronco em rigs com outros nomes (Mixamo) e a correção que mantém armas e armaduras no lugar. |
| `systems/combat.gd` | Resolução do golpe do jogador: corpo a corpo pela hitbox, disparo por projétil, e os efeitos de cada acerto (`apply_hit`). |
| `systems/hitbox.gd` | Acerto por toque (`Hitbox`): cápsula da arma, do punho ou da garra seguindo a animação, cápsulas dos corpos, varredura em volta do impacto e alcance medido de cada arma. |
| `systems/animacoes.gd` | `Animacoes.impact`: momento do impacto de cada golpe, lido de `animacoes.json`. |
| `systems/shop.gd`, `ui/ui_shop_window.gd` | Mercador (`ShopSystem`): estoque por andar, preços, comprar, vender e o lugar dele na sala de entrada; janela da loja. |
| `systems/containers.gd` | Baús e pilhas no chão: ids, proximidade, guardar, deixar. |
| `systems/item_use.gd` | Comer, beber, tratar, ler o mapa e equipar a partir dos dados do item. |
| `systems/save_system.gd` | Save JSON (versão 4), validação, estado por andar e conhecimento. |
| `systems/labyrinth_generator.gd` | Gera um andar por semente e o valida (alcance, chefe, selo, ids). |
| `systems/projectile.gd` | Flechas e virotes em voo: paredes, monstros atravessados, munição presa e recuperável. |
| `proficiency_tree.gd` | Leitura de `proficiencias.json`: atributos, curva, ramos e habilidades. |
| `character_sheet.gd` | O aventureiro da run: atributos, experiência por ramo, domínio das armas, habilidades desbloqueadas e efeitos dos atributos. |
| `systems/game_camera.gd`, `systems/aim_marker.gd`, `systems/input_setup.gd` | Câmera (isométrica ou terceira pessoa), marcador de mira, teclas. `InputSetup` também tem as teclas padrão da barra de habilidades (Q, R, F, G), o nome curto de cada tecla (inclusive "Num 1") e quem já usa cada tecla. |
| `systems/gamepad.gd` | Controle: qual aparelho está em uso (`active`, sinal `changed`), marca e nomes dos botões, combate, mira, barra rápida e vibração. Os botões vão por posição, com os nomes do Xbox (`"a"` é o de baixo). |
| `ui/ui_pad_nav.gd` | Anda pelas janelas com o controle. Acha sozinho os botões e as linhas de item da janela aberta (`ui.pad_scope`), escolhe o vizinho pela posição na tela, mostra a ficha e as dicas de botão. As janelas não sabem que ele existe. |
| `ui/ui_pad_glyph.gd` | Desenho de cada botão, conforme a marca do controle. |
| `quick_bar.gd` | Barra rápida (`QuickBar`): 9 espaços nas teclas 1 a 9, qualquer item em qualquer espaço; usar equipa ou guarda arma, veste ou tira armadura, come, trata. Vai no save. |
| `systems/techniques.gd`, `technique_book.gd` | Habilidades: cálculo, validação, destrave e cópias (`Techniques`); montagem, barra e recarga do aventureiro (`TechniqueBook`). |
| `systems/technique_moves.gd` | O que um passo faz além do golpe: salto, arma que cresce junto com a hitbox, bater com o pomo, sair só depois de aparar, puxar, derrubar e abrir a guarda. |
| `ui/ui_technique_window.gd` | Janela de habilidades (T). |
| `systems/psx_filter.gd` | Filtro de PlayStation: pós-processamento, materiais com vértices presos à grade e texto do mundo nítido. |
| `systems/vfx.gd` | Efeitos visuais (`Vfx`): sangue, clarões, faíscas, poeira, fumaça, chamas e o tremor das luzes de fogo. |
| `ui.gd` + `ui/` | `DungeonUI`, o HUD: um arquivo por painel (ver comentários no topo de cada um). `update_hud(true)` roda todo quadro e atualiza barras e recargas; o que olha o andar em volta (indicadores, o que a tecla E faz, o recipiente mais perto, janelas abertas) vai 10 vezes por segundo. Chamado sem argumento, depois de uma mudança, atualiza tudo. Cores de tema mudam só quando mudam (`UiStyle.set_color`). |
| `map_view.gd` | Mapa explorado. O grande (M) dá zoom com a roda, anda arrastando e volta ao centro num duplo clique; desenha só quando algo muda e só as células dentro da janela. |
| `game_audio.gd` | `GameAudio`: os sons e as vozes posicionais. |

## Armas

- **Estilos** (`style` em `itens.json`): `slash` (corte), `thrust` (estocada), `smash` (pancada) e `shoot` (projétil com `ammo`, `ammo_extra`, `projectile_speed`, `pierce`). Nos três primeiros o golpe acerta o que a arma toca, sem limite; cada corpo a mais leva a parte `corte` do dano.
- **Sequência** (`golpes`): lista de passos do ataque normal, um por clique. Campos no `_sobre` do `itens.json`; `Techniques.step(stats, i)` devolve os números de um passo prontos. O peso da arma só segura depois do último.
- **Munição:** `ammo` é a principal e `ammo_extra` as outras que a arma aceita (flecha de osso, larga…). A munição escolhida na barra rápida (`main.chosen_ammo`) vale para a arma que a aceita (`main.ammo_for`); `Items.with_ammo` aplica o que ela muda (`damage_mult`, `bleed`, `knockback`, `pierce`).
- **Efeitos:** `sneak_mult` (monstro desprevenido), `bleed` (`dps`, `time`), `crush` (monstros `armored`), `stagger` (segundos), `knockback` (3 é o normal).
- **Tempo do golpe:** `windup` é o preparo até o golpe acertar; `cooldown` é o golpe inteiro. O delay depois do acerto (`cooldown` − `windup`) depende do peso da arma (`classe`: leve, media, pesada); armas pesadas têm muito dano por golpe e delay alto. Lentidão e trava de virar duram 90% do `cooldown`; a esquiva volta na metade do delay (`DungeonPlayer.DODGE_AFTER`) e corta a lentidão. Depois disso, o peso da arma segura só o próximo golpe por mais 0,1 s por kg (`DELAY_PER_KG`). A animação dura `windup` / `impacto` para acertar no fim do preparo. Números e tabela em `BALANCO.md`.
- **Modelo:** `Visuals.item_model(id)` usa `assets/armas/<id>.glb` ou `assets/itens/<id>.glb` se existir; senão o modelo do item `base` (com `escala_modelo`, como o arco longo feito do arco); senão os `blocks` provisórios; senão o modelo compartilhado de `model`. Os objetos do MegaKit pegam a cor dos vértices (`Visuals.use_vertex_colors`). Na mão: `rotacao_mao`, `escala_mao`, `alinhar_ao_golpe` e `mao` (`esquerda` para o arco).
- **Animação:** `animacao` é o nome desejado; enquanto o personagem não a tiver, `DungeonPlayer.attack_animation` usa a mais próxima. A duração sai de `Animacoes.impact` (o momento do impacto medido na animação); `impacto` no item é só a reserva.
- Especificação para modelos e animações: `../arte/ARMAS_ESPEC.md`.

## Acerto por toque

Desde 24/12/2026 (`systems/swing.gd` e `systems/hitbox.gd`):

- **O golpe dura.** `Swing` acompanha a animação do ataque: a cada quadro de física varre a forma da arma do ponto anterior ao atual, em passos curtos, e chama `on_touch` na hora em que ela encosta em um corpo, uma vez por corpo. A pose vem do relógio do golpe, então dá o mesmo resultado em qualquer taxa de quadros. Não existe raio, cone nem limite de alvos.
- **Forma da arma** (`Hitbox.shape`): cápsulas medidas dos vértices do modelo: fio, cabeça atravessada (martelo, machado, foice…) e cabo, que fere pouco (`SHAFT_DAMAGE`).
- **Corpos** (`Hitbox.enemy_body`): uma cápsula em pé ou, para os bichos baixos e largos, a lista `corpo` do monstro em `inimigos.json`. Bicho mais baixo que `Hitbox.LOW` ganha folga em cima e dos lados para os golpes do jogador (`hurt_body`). `Swing._bend_for` testa o próprio golpe e dobra a cintura (`systems/waist.gd`) só o necessário para a arma encostar.
- **Quem apanha depois** no mesmo golpe recebe a fração `corte` do dano (`Combat.land`).
- **Passos** (`golpes` em `itens.json` e `tecnicas.json`): animação, tempo, recuperação, dano, avanço do corpo, giro, empurrão. `Techniques.step` resolve as stats de cada um; `player.gd` toca a sequência; `technique_moves.gd` faz o que vai além do golpe.
- **Monstros:** `Swing.of_monster` (garra ou arma na mão) e `BodySweep` (investida, salto, garra esquerda e as partes animadas de `CreatureVisual.strike_capsules`). No máximo dois agressores por vez (`Encounters`).
- **O que ainda é zona, de propósito:** explosão e fogo no chão (`Danger`) e a onda (`EnemyShot.Wave`), que só acerta na frente do anel.
- **Alcance mostrado:** `range` é medido por `tools/medir_alcance.gd`. Rodar de novo depois de trocar modelo, pega ou animação de golpe.
- **Corpos em movimento** usam o modo flutuante do Godot, travados na altura: o jogo é plano, e a lógica de chão parava o corpo ao raspar numa quina.
- F3 mostra as cápsulas no jogo. Captura: `tests/hitbox_capture.gd`. Testes: `tests/hitbox_test.gd`, `fluidez_test.gd`, `tecnicas_test.gd`, `monstros_test.gd`; `tests/partida_bot.gd` joga a descida inteira.

## Loja

- **Mercador** na sala de entrada de cada andar, encostado numa parede, fora do caminho (`ShopSystem.merchant_cell`); a célula dele é sólida para os monstros. Modelo `assets/originais/mercador.glb`.
- **Estoque** sorteado por (semente, andar) a partir de `loja.json` (`ShopSystem.roll_stock`); guardado por andar (`floor_states["shop"]`) e no save (`loja`).
- **Raridades** (`Drops.shop`): uma relíquia por andar, duas a partir do 4º, sempre das que o jogador não tem, e às vezes uma arma especial. Relíquia à venda, em baú ou em monstro é o item `reliquia_<id>`, criado por `Items` a partir de `reliquias.json`; ao ser pega, `main.take_relic` aplica na hora, e a repetida vira vinténs.
- **Preços:** compra = `valor` × (1 + `compra` × (andar − 1)), arredondado para cima, mínimo 1; venda = `valor` × `venda`, arredondado para baixo (0 = ele não compra). A arma em mãos e a armadura vestida não aparecem para vender. O dinheiro é o vintém (`coin`, peso 0). Ferro e ametista só servem para vender.
- **Janela** (E perto do mercador): estoque e mochila lado a lado, com preço, botões e arrastar entre as listas. O jogo pausa enquanto ela está aberta.

## Itens

- **Comida e bebida:** `food` sacia; `heal` também cura; `bebida` dá para beber mesmo de barriga cheia. O menu diz Comer, Beber, Aplicar ou Ler.
- **Gazuas:** `arrombar` (`ordem`, `bonus` na chance, `quebra` multiplica a chance de quebrar, `sempre` = nunca falha). `Items.lockpicks`, `main.lockpick_tool` (a melhor que você tem) e `main.pick_chance_with`.
- **Mapa rabiscado:** `revela_mapa` mostra o andar inteiro (`main.reveal_floor`).

## Personagens e animações

- **Modelos:** aventureiro, mercador e os cinco monstros saem do pacote Characters PSX (rig do Mixamo) por `../arte/fontes/personagem_psx/personagens.gd`, que também grava `data/animacoes.json`.
- **Animações:** Universal Animation Library (Quaternius) e um golpe do Mixamo, transferidos para o rig; os outros golpes, a garra e a pancada do capataz são poses escritas no script (direção dos membros e da arma, giro, inclinação, pernas, mão esquerda no cabo por IK). No parado, no andar, na corrida e na guarda, `segura` prende o braço da arma numa pose por cima do movimento da biblioteca. Os golpes começam e terminam na pose da guarda.
- **Aventureiro (25/12/2026):** `../arte/fontes/forja/heroi_mixamo.py` passa para ele a captura de movimento do Mixamo e das duas Universal Animation Library e grava no `.glb` e em `data/animacoes.json`. As tabelas `GOLPES`, `ESTOCADAS` e `RESTO` dizem de que clipe vem cada animação. `movimento.py` casa braço e mão por dois eixos (para onde aponta e para onde dobra); só com um o pulso saía torto. `bracos.py` põe os braços atrás da arma: a arma tem um caminho, desvia do corpo e do chão, e cada braço acha o cotovelo e a volta da mão no cabo que menos dobram o pulso, olhando o golpe inteiro. A tabela `LEVA` diz como ele carrega cada porte de arma em cada postura, `ARCO` faz o mesmo para o arco, e `ESTOCADAS` e `ESPETA` dizem de onde a arma sai e onde a ponta chega. `ritmo` e `freia` abrem o tempo onde algo giraria rápido demais, sem mudar a fração do impacto. As de `TECNICA` (giro, salto, investida, arremesso) vêm de `tecnicas.glb` com a coreografia de antes até o golpe. O `.glb` é gravado a 60 quadros por segundo e o `.import` pede `animation/fps=60`. `acabamento.py` faz o resto: põe no esqueleto os ossos de pano (`Cape`, `Skirt`) e de torção (`ForeArmTwist`), refaz os pesos deles, simula a capa e a barra e grava o resultado nas animações (não há física em jogo), prende o pé que está no chão e vira o rosto para a frente. Nos laços de andar o pé recua na velocidade da tabela `ANDA`, que tem de bater com `DungeonPlayer._locomotion`. `tests/animacoes_video.gd` grava todas num vídeo.
- **Monstros e mercador (25/12/2026):** `../arte/fontes/forja/monstros_mixamo.py` faz o mesmo para os quinze modelos de duas pernas e o mercador. As tabelas `ZUMBI`, `SOLDADO`, `GIGANTE` e `MONSTROS` dizem de onde vem cada movimento. Rode depois de `criaturas.py`, `originais.py` ou `bichos.py`, que devolvem as animações antigas. As pernas dos golpes, dele e do herói, vêm de `passos.py`.
- **Qual animação o monstro usa:** `MonsterAnims.of_action` escolhe pela ação do golpe (`disparo`, `conjura`, `pancada`); o campo `animacao` do passo em `inimigos.json` manda mais. Parado depois do golpe ou atordoado, `DungeonEnemy._settle` leva o corpo de volta à guarda.
- **Tempo:** o golpe do aventureiro dura `windup` / `Animacoes.impact`, e o do monstro toca na velocidade em que o impacto cai no fim do preparo. A caminhada deixa o ritmo dela em `speed_scale` (mais lento ao acelerar ou com peso); golpe, esquiva e dano voltam esse valor para 1 antes de tocar (`animate_action`), senão o golpe dado andando chegava depois do dano.
- **Repetição:** quais animações repetem (parado, andar, correr, guarda, agachado, bloqueio, falar, com as variantes de porte) fica em `Visuals.LOOPING` e é aplicado uma vez quando o modelo é carregado; `Visuals.play` só toca.
- **Pegada (17/10/2026):** a arma fica dentro da mão fechada. `MOUNTS` (e `GRIP` no script dos personagens) põe o cabo no eixo em que os dedos se fecham, com a cabeça ou o gume (+X da arma) para o lado dos nós dos dedos e a origem no meio do punho; `rest_rotation` é zero, a não ser que o item tenha `rotacao_mao`. Os dedos se fecham por trilhas próprias em todas as animações do aventureiro (`FIST`), e a mão esquerda só fecha quando segura algo. As hastes com `alinhar_ao_golpe` apontam na linha do golpe por `DungeonPlayer.aim_held`, que calcula a partir da pose do osso no mesmo quadro.
- **Jeito de carregar:** `porte` no item (`duas`, `haste`, `besta`, `arco`) escolhe as variantes `_duas`, `_haste`, `_besta` e `_arco` do parado, andar, correr, guarda, agachado e bloqueio; sem arma, `_livre` (braços soltos, guarda de punhos). `DungeonPlayer.locomotion` troca pela variante quando o rig a tem (`carry_suffix`).

## Atributos e proficiências

- **Atributos** (Força, Vigor, Agilidade, Destreza) são escolhidos no início de cada run (painel "Novo personagem"): 25 pontos (`criacao.pontos`), começando em 5 cada, ou seja, 5 livres; de 2 a 9 por atributo. Mudam carga, vida, fôlego, esquiva e passo, e definem o potencial de cada ramo: velocidade de aprendizado (0,6 + 0,08 × atributo) e nível máximo (10 + 4 × atributo).
- **Fôlego** (`folego` em `proficiencias.json`): recuperação 20,8/s (7,8 com fome), corrida 8/s, esquiva 12,5 (−0,5 por Agilidade acima de 5, −0,3 por nível de Acrobacia, mínimo 5), guarda metade do dano segurado (mínimo 2). Gastos pela metade e recuperação ×1,3 em 15/10/2026, junto com os custos das armas, dos objetos e dos talentos.
- **Arma inicial:** o mesmo painel oferece só as oito armas básicas (`arma` de cada ramo em `proficiencias.json`, lidas por `ProficiencyTree.basic_weapons`); `main.choose_weapon` troca a espada pela escolhida. O arco vem com `criacao.municao_inicial` (20) flechas. De arma comum o mercador só vende as básicas; as outras vêm de baú (`saque.json`) e de monstro (`solta` em `inimigos.json`).
- **Ramos** (`proficiencias.json`, versão 4), sem subcategorias, em quatro `grupos`:
  - *Armas:* Espada, Rapieira, Adaga, Martelo, Machado, Lança, Foice e Arco. Toda outra arma treina um deles (`proficiencias` em `itens.json`): sabre e montante treinam Espada, maça e soco treinam Martelo, picareta treina Machado, alabarda e tridente treinam Lança, besta e funda treinam Arco.
  - *Combate:* Bloqueio, Armadura pesada, Atletismo.
  - *Furtividade:* Furtividade, Armadura leve, Acrobacia, Arrombamento.
  - *Sobrevivência:* Tratamento.
  - Fora por enquanto: magia, Alquimia, Reparo (precisa de durabilidade por item), Comércio e Oratória (o mercador chegou em 16/10/2026, mas o preço ainda não depende de perícia).
- **Experiência** vem do que o personagem faz:

| Ramo | Treina com |
| --- | --- |
| Ramo da arma | dano causado (o monstro inteiro vale o seu `xp` em `inimigos.json`, +25% por andar); sangramento também conta. Socos treinam Martelo (perfil `punhos` em `proficiencias.json`) |
| Bloqueio | dano segurado pela guarda (botão direito com arma corpo a corpo ou punhos, golpe de frente) |
| Armadura leve / pesada | dano absorvido pela armadura vestida |
| Atletismo | metros corridos fora do abrigo; ×5 quando algum monstro está te perseguindo |
| Furtividade | andar agachado (C) perto de um monstro que não te viu (limite por monstro, `sneak_budget`) e ataques furtivos |
| Acrobacia | escapar de um golpe esquivando |
| Arrombamento | cada tentativa com gazua; abrir ensina 4× mais que falhar |
| Tratamento | curar um ferimento real |

- **Divisão:** a experiência de um golpe se divide pelo caminho da arma sem contar duas vezes (`divisao`: 1 ramo 100%; 2 ramos 50/50; 3 ramos 40/35/25, da raiz para a ponta). **Domínio** de uma arma = nível que a soma da experiência do caminho alcança, por isso armas de um, dois ou três ramos evoluem no mesmo ritmo, e praticar uma espada ajuda as outras pela raiz. Cada nível de domínio dá +4% de dano e −2% de fôlego (até −30%).
- **Efeitos por nível** (`dominio`, dobrados em 15/10/2026): guarda +2,4%/nível; proteção da armadura +4%/nível e penalidades −5%/nível; corrida −2,4% de fôlego/nível; distância de detecção agachado −3%/nível; chance de arrombar +8 pontos/nível; esquiva −0,3 de fôlego/nível (a esquiva custa a metade desde a revisão do fôlego); cura +4%/nível. Os limites de cada função da ficha continuam (guarda até 85%, proteção até 70%, penalidade até 40% do original, esquiva no mínimo 10 de fôlego etc.), agora alcançados na metade dos níveis.
- **Habilidades** (`perks`) destravam por nível de ramo. As das armas mudam os números da arma (`CharacterSheet.weapon_stats`); as outras entram nas funções da ficha (`block_reduction`, `armor_protection`, `armor_penalty_mult`, `armor_noise`, `sprint_cost_mult`, `sneak_detection_mult`, `sneak_attack_mult`, `pick_chance`, `pick_break_chance`, `dodge_cost`, `heal_mult`).
- **Anti-repetição:** acima de 3 + 4 × andar do monstro, a experiência cai pela metade a cada 1,5 nível.
- **Save antigo:** `migracao` renomeia ramos (Esquiva → Acrobacia); ramos desconhecidos são descartados.
- **Morte:** o save da run (com o aventureiro) é apagado; o conhecimento não guarda proficiências.
- Simulação do ritmo com o código real: `godot --headless --path jogo -s res://tests/progression_sim.gd`.

## Guarda, armaduras, furtividade e fechaduras

- **Guarda** (`DungeonPlayer.can_block`, `receive_damage`): segurando o botão direito com arma corpo a corpo ou punhos, golpes num cone de 140° à frente perdem 40% (punhos: 25%) e gastam fôlego igual ao dano segurado (mínimo 4). Sem fôlego a guarda quebra. A pancada em área do capataz não é bloqueável (`blockable = false`). Arco e besta não bloqueiam.
- **Armaduras** (tag `ARMADURA` em `itens.json`): `armor_type` leve ou pesada, `protection` (parte de cada golpe absorvida, depois da guarda), `speed_penalty`, `regen_penalty` (recuperação de fôlego) e `noise` (aumenta a distância em que os monstros te notam). Vestir/tirar pelo inventário; `InventoryData.armor` vai no save. Aparece no tronco do personagem (osso `spine`); o campo `corpo` (`pos`, `escala`) ajusta os blocos provisórios.
- **Furtividade** (C): passo a 55%, quase sem som de passos. Um monstro nota a `sight × detection_mult`: de pé 1,0; agachado 0,5 de frente e 0,3 fora do cone de visão dele (120°); correndo 1,47; armadura barulhenta multiplica tudo. Golpe agachado em monstro desprevenido: ×1,5 com qualquer arma (×2 com a habilidade), somando ao bônus próprio da adaga.
- **Fechaduras:** baús podem ter `lock` 1–4 (simples, média, difícil, de mestre). Trancado, o conteúdo fica escondido e nada entra ou sai. Gazua (`FERRAMENTA`): chance = 60% − 20% por dificuldade acima de simples + 4% por nível de Arrombamento (+15% com a habilidade), entre 5% e 95%; falhar quebra a gazua em 50% das vezes (25% com a habilidade). `main.attempt_lockpick(container, roll, break_roll)` aceita dados fixos nos testes.
- **Gerador:** `LabyrinthGenerator._roll_lock` sorteia fechaduras com um gerador próprio, então ligar ou ajustar fechaduras não muda o resto do andar de uma semente. Tesouro 80%, covil 40%, suprimentos 25%, combate 15%; o relicário do chefe nunca. Dificuldade 1 + (andar − 1) / 2, +1 no tesouro, ±1, entre 1 e 4.
- **Animações opcionais:** quando o personagem tiver `soco`, `bloqueio`, `furtivo` ou `furtivo_andar`, o jogo usa; até lá, ataque, guarda e caminhada normais.

## Habilidades

Decisões de 15/10/2026: só físicas por enquanto (a magia vem depois); montar em qualquer lugar fora de combate; tudo destrava pela proficiência. Modelo do dono do projeto: cada **habilidade** existe uma vez, com características fixas, e tem **slots** onde vão **objetos**; quanto maior o nível, mais slots; objetos vão em qualquer habilidade onde façam sentido; cada cópia de objeto fica em uma habilidade por vez, e a proficiência dá mais cópias.

- **Dados** (`tecnicas.json`, versão 2): `formas` = habilidades (`slots` máximos, `slot_a_cada`, `recarga`, `efeitos`, `requer`); `objetos` (`requer`, `copias` = níveis do ramo que dão cada cópia, `estilos` só onde não faria sentido, `efeitos`).
- **Montagem** em `game.techniques` (`TechniqueBook`): `configs` (habilidade → objetos na ordem dos slots), barra de 4 (cada habilidade num lugar só) e recarga por habilidade.
- **Teclas da barra:** escolhidas pelo jogador na janela T (`main.technique_keys`, padrão Q, R, F, G, salvas em `user://configuracoes.cfg`, seção `[teclas]`). Qualquer tecla livre serve, inclusive as do teclado numérico; os números de cima são da barra rápida e as teclas do jogo são recusadas com o motivo; uma tecla já usada em outro espaço troca de lugar com ele. O próximo aperto depois de clicar no espaço vira a tecla (`UiTechniqueWindow.capture_key`, chamado por `ui._input`); Esc cancela. Mudanças valem na hora.
- **Números:** `Techniques.stats` parte de `CharacterSheet.weapon_stats` da arma em mãos, aplica os efeitos da habilidade e depois os de cada objeto **na ordem dos slots**. `multiplica` escala o valor atual, inclusive o que objetos anteriores somaram; `soma` acrescenta (`disparo` dá outro valor em armas de disparo); `minimo` garante um piso; `define` troca o valor.
- **Habilidades básicas** (Corte, Estocada, Pancada, Disparo, Soco) tocam a sequência inteira da arma num aperto; slots pelo domínio da arma (1 + (domínio − 1) / 5, até 3). As **destraváveis** têm movimentos próprios (`golpes` em `tecnicas.json`: giro de 360°, corrida, salto, recuo, puxão, arremesso) e todo ramo de arma destrava pelo menos uma; slots pelo nível do ramo: 1 + (nível − nível de destrave) / 4, até 2.
- **Objetos nos passos:** além dos números da arma, um efeito pode mexer no primeiro, no último ou em todos os passos, ou repetir o último.
- **Objetos e cópias:** 28 objetos; cada um vem de um ramo (`requer`) e ganha cópias nos níveis de `copias`. Todo ramo dá pelo menos um. Campo `cura`: vida por acerto, em `Combat.apply_hit`. A janela mostra primeiro os objetos que o aventureiro tem e rola o resto. Cópias em uso acima das que o aventureiro tem tornam a habilidade inválida, com o motivo (acontece depois da morte).
- **Armas em par** (`duplas` em `itens.json`: adagas, facas e punhais): uma em cada mão. O passo com `mao: esquerda` usa a cópia espelhada da animação (`systems/mirror_anim.gd`, sufixo `_canhota`), e a hitbox segue essa mão.
- **Recarga:** a da habilidade + 0,75 s por objeto. **Treino:** golpes treinam o caminho da arma; cada objeto usado dá 1,5 de experiência ao ramo que o dá.
- **Execução:** `DungeonPlayer.use_technique(slot)` valida (`Techniques.problem`), mira no cursor e toca os passos da habilidade; o fôlego é cobrado uma vez, no começo.
- **Fora de combate:** `main.in_combat()`; com monstro caçando, a janela mostra o aviso e não muda nada; a barra continua livre.
- **Avisos:** subir de nível anuncia habilidade nova e cópia nova de objeto. Os bônus passivos de nível 5 e 10 da proficiência passaram a se chamar **talentos**.
- **Save e morte:** o save guarda a montagem e a barra (lê também o formato anterior, de receitas com nome); o conhecimento guarda a montagem, que volta no próximo aventureiro com a barra vazia.
- Captura: `tests/techniques_capture.gd`.

## Filtro PSX

- **Pós-processamento** (`PsxFilter.POST_SHADER`) num `CanvasLayer` de camada 0, abaixo do HUD (camada 1): a imagem é tirada em blocos (`STRENGTHS`: cerca de 540 linhas no leve, 300 no forte), cada bloco é a média dos seus pixels, e a cor cai para 15 bits (`COLOR_LEVELS` = 32 por canal) com pontilhado ordenado 4×4.
- **Materiais:** todo `StandardMaterial3D` opaco e iluminado vira um `ShaderMaterial` (`SURFACE_SHADER`) com a mesma cor, textura, cor de vértice, rugosidade, metal e emissão, textura lida sem suavização e vértices presos à mesma grade de 300 linhas (o tremido do PS1). A troca acontece quando o nó entra na árvore (`node_added`, adiada para o fim do quadro); lotes de `MultiMeshInstance3D` recebem uma cópia da malha. Materiais transparentes, sem sombra (anéis, chamas) e com `no_depth_test` ficam como estão.
- **Texto do mundo:** cada `Label3D` sai da câmera (`layers = 0`) e é desenhado como `Label` 2D nítido na posição projetada, com o mesmo tamanho na tela (`font_size × pixel_size × altura da janela / camera.size`).
- **Liga/desliga:** botão "Filtro PSX" na pausa (desligado, leve, forte); `main.set_psx_strength` guarda a escolha em `user://configuracoes.cfg` (`[video] psx_forca`). Desligar devolve os materiais originais, guardados em metadados de cada nó. Padrão: ligado.
- Captura de comparação: `tests/psx_capture.gd`.

## Câmera

- **Dois modos** (`GameCamera.mode`, botão "Câmera" na pausa, salvo em `user://configuracoes.cfg`, `[video] camera`): `iso` (ortográfica isométrica, padrão) e `terceira` (perspectiva, atrás do personagem).
- **Terceira pessoa:** pivô na altura do ombro (1,55 m), giro (`yaw`) e inclinação (`pitch`, de −1,15 a 0,35 rad) pelo mouse, `SpringArm3D` de 2 a 6 m (roda do mouse) que bate nas paredes (camada 1), 0,45 m à direita do ombro. `GameCamera.forward()` e `move_direction()` dão a direção do olhar e do andar; `DungeonPlayer.aim_mouse` vira o personagem para onde a câmera olha, então golpes, tiros e habilidades vão para a mira (`ui.crosshair`).
- **Paredes da frente:** `WorldBuilder` monta, em cada área, dois lotes (`parede_frente_baixa`, cortado a 19% para a isométrica, e `parede_frente_alta`, inteiro; metadado `frente` = `baixa` ou `alta`) e `WorldBuilder.apply_view` mostra um ou outro. As colisões são as mesmas.
- **Névoa:** o `WorldEnvironment` ("Ambiente") liga uma névoa escura só na terceira pessoa, escondendo o fundo dos corredores e o céu aberto sobre as paredes.
- **Cursor:** `main.update_cursor` prende o mouse na terceira pessoa e solta quando `ui.cursor_needed()` (mochila, mapa, pausa, janelas H, P e T, fim da run, criação ou Alt).
- **Texto do mundo** com o filtro PSX: em perspectiva, o tamanho segue a distância e um texto atrás de parede some (raio da câmera até o rótulo).
- Captura: `tests/terceira_capture.gd`.

## Efeitos visuais

- **Folhas:** `assets/vfx/*.png`, pequenas (32 a 69 px por quadro), feitas a partir do Brackeys VFX Bundle por `../arte/fontes/vfx/preparar_vfx.py`; a grade de cada uma fica em `assets/vfx/folhas.json`. O importador está com `detect_3d/compress_to=0`, para o editor não comprimir as folhas.
- **Desenho:** cada efeito é um `MeshInstance3D` com `QuadMesh` e o `ShaderMaterial` de `Vfx.SHADER`, que vira o quadro para a câmera (ou só em volta do eixo Y, nas chamas), escolhe o quadro da folha e lê sem suavizar. O filtro PSX não troca esse material; a imagem final passa pelo pós-processamento como o resto.
- **Efeitos de uma vez** (`Vfx.burst`): cópia do material com o quadro avançado por um `Tween`; o nó entra no grupo `efeitos` e se apaga quando a folha acaba. Ficam um pouco à frente do corpo, na direção da câmera, para não sumirem dentro dele.
- **Chamas** (`Vfx.flame`): grupo `chamas`, um material só para todas; o quadro sai do tempo e da posição, sem script por tocha. As luzes de tocha e da fogueira tremem por `Vfx.Flicker` (um nó por andar, `LuzesTremulas`), 15 vezes por segundo e só perto da câmera.
- **Rastro da lâmina** (`Vfx.swing_trail`): faixa clara por onde a hitbox passou, que some em 0,18 s.
- **Onde aparecem:** acerto em monstro (`Combat.apply_hit` → `Vfx.enemy_hit`: sangue e clarão; faíscas em blindado sem arma que esmaga; estouro grande em ataque furtivo, armadura esmagada ou atordoamento forte); sangramento (gota a cada 0,5 s); morte (fumaça); aventureiro ferido (sangue) e guarda (faíscas do lado do golpe); esquiva e avanço (poeira); pancada no chão (anel de poeira); flecha na parede (clarão e poeira).
- Captura: `tests/vfx_capture.gd`.

## Testes e ferramentas

O jogo exportado não leva `tests/`, `tools/` nem documentos (`export_presets.cfg`: `exclude_filter`); as suítes rodam pelo projeto. Pacotes de entrega: `../empacotar.sh` (jogo, revisão, documentos e arte separados). Capturas de revisão ficam em `../revisao/`.

- `tests/runtime_test.gd`: suíte no mundo fixo. `godot --headless --path jogo -- --test`.
- `tests/labyrinth_test.gd`: suíte do labirinto. `godot --headless --path jogo -- --test-labirinto --seed=777`.
- `tests/controle_test.gd`: joga com um controle simulado, passa por todas as janelas e confere que dá para chegar em cada opção. `godot --headless --fixed-fps 60 --path jogo -s res://tests/controle_test.gd -- --seed=777`.
- `tests/controle_capture.gd`: as telas como o controle mostra; `--marca=xbox`, `ps` ou `nintendo` (precisa de tela).
- `tests/generator_check.gd`: gera muitos andares e aponta problemas. `godot --headless --path jogo -s res://tests/generator_check.gd -- 60 4`.
- `tests/labyrinth_capture.gd`: capturas do labirinto (precisa de tela).
- `tests/weapons_capture.gd`: armas em mãos e em uso (precisa de tela).
- `tests/proficiency_capture.gd`: criação de personagem, janela de proficiências e aviso de nível (precisa de tela).
- `tests/skills_capture.gd`: armaduras no corpo, guarda, furtivo, baú trancado, dica de armadura e janela agrupada (precisa de tela).
- `tests/psx_capture.gd`: as mesmas cenas com e sem o filtro PSX (precisa de tela).
- `tests/techniques_capture.gd`: janela de habilidades, Corte giratório em uso e janela travada em combate (precisa de tela).
- `tests/barra_capture.gd`: barra rápida com itens, janela T escolhendo tecla e a lista de controles (precisa de tela).
- `tests/balanco_capture.gd`: dicas das armas com peso, delay e esquiva (precisa de tela).
- `tests/vfx_capture.gd`: tochas, fogueira, sangue, golpe forte, faíscas, poeira, fumaça e o mesmo acerto sem o filtro (precisa de tela).
- `tests/hud_capture.gd`: capturas do HUD para revisão (precisa de tela).
- `tests/loja_capture.gd`: o mercador e a janela da loja (precisa de tela).
- `tests/animacoes_capture.gd`: golpes do aventureiro e dos monstros no jogo (precisa de tela).
- `tests/animacoes_folhas.gd`: uma folha por animação do herói, dos monstros, dos bichos e do mercador, de frente, lado e costas (precisa de tela).
- `tests/luta_video.gd`: o robô lutando alguns segundos contra cada monstro, filmado de lado. Mostra as passagens entre animações, que as folhas não mostram (precisa de tela; use com `--write-movie`).
- `tests/hitbox_capture.gd`: cápsulas da hitbox, rastro da lâmina e bote do monstro (precisa de tela).
- `tools/render_icons.gd`: gera os ícones dos itens a partir dos modelos (`-- ids` para só alguns).
- `tools/medir_alcance.gd`: mede o alcance da hitbox de cada arma e grava em `range`.
- `tools/calibrar_bote.gd`: mede até onde a garra de cada monstro alcança e o `lunge` que leva o toque até a distância de ataque.
- `tests/auditoria_capture.gd` + `tools/auditoria_folhas.py`: todas as animações quadro a quadro, de lado e de frente, em folhas de revisão (precisa de tela).
- `tests/estudio_capture.gd` + `tools/estudio_folhas.py`: num estúdio vazio, cada quadro de cada animação com cada arma (e de punhos), de lado e de frente, uma folha por arma e animação, com índice em HTML (precisa de tela; `-- ids` ou `--anims=` para só algumas).
- `tools/tabela_balanco.py`: tabela de `BALANCO.md`.

## Ainda por fazer na etapa 8

Os textos da interface (botões, dicas, mensagens) ainda estão no código. Eles vão para `textos.csv` quando o idioma da versão 1.0 for decidido (etapa 3), para não traduzir duas vezes.
