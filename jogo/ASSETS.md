# Assets e procedência

## Resumo (24/12/2026)

| O quê | De onde | Licença |
| --- | --- | --- |
| Cenário, móveis, baús, tochas, moeda e os modelos antigos | Criação própria (Blender), `assets/originais/` | do projeto |
| Os cinco monstros das Cisternas | Criação própria (`../arte/fontes/forja/originais.py`), sobre os esqueletos do Characters PSX | do projeto / CC0 |
| Aventureiro e armaduras | Criação própria (`../arte/fontes/forja/heroi.py`, `heroi_animacoes.py`, `armaduras.py`), sobre o esqueleto do Characters PSX | do projeto / CC0 |
| Animações | Universal Animation Library (Quaternius), Mixamo (Sword and Shield Pack) e poses escritas no projeto | CC0 / termos do Mixamo |
| Armas, munição, comida, remédios, ferramentas e tesouros | Criação própria (`../arte/fontes/forja/`: `armas.py`, `armas_comuns.py`, `itens.py`) | do projeto |
| Efeitos visuais | Brackeys VFX Bundle | CC0 |
| Fonte | Inter | SIL OFL 1.1 |

**Declaração de IA para a Steam:** as 13 armas do 3D Fantasy Weapons Pack, geradas por IA pelo autor do pacote, saíram do jogo em 24/12/2026. Mas os modelos e texturas da forja (`../arte/fontes/forja/`) saem de programas escritos pelo Claude, uma IA, a pedido do dono. O questionário da Steam pergunta sobre conteúdo feito com ajuda de IA: a declaração continua necessária, com esse texto.

## Biblioteca própria

Os modelos próprios estão em `assets/originais/`. Geometria, texturas procedurais e esqueleto foram criados para este projeto usando Blender. Não houve compra, assinatura, geração por serviço pago ou importação de imagens de Project Zomboid.

- Fonte editável: `../arte/fontes/dungepm_modelos.blend`.
- Gerador reproduzível: `../arte/fontes/gerar_modelos.py`.
- Texturas fonte: `../arte/texturas/`.
- Inventário técnico de meshes e triângulos: `assets/originais/MANIFESTO.json`.
- Referências visuais e observações: `../arte/REFERENCIAS.md`.
- Regeneração: `blender --background --factory-startup --python arte/fontes/gerar_modelos.py` a partir da raiz do projeto.

Os modelos de `assets/originais/` feitos no Blender são produção original do projeto. O `aventureiro_psx` e o `mercador` antigo ficam na mesma pasta e vêm do Characters PSX (seção "Personagens"). Os cinco monstros, as armas e os objetos são da forja. Não foi atribuída uma licença pública de redistribuição ao código ou à arte; essa escolha fica com o proprietário do projeto.

## Histórico do bloco inicial

A pasta `../arte/historico/kenney/` conserva os modelos usados no primeiro bloco funcional, com o texto original da licença CC0. Ficam fora do jogo.

Fonte anterior: [Kenney — Mini Dungeon](https://kenney.nl/assets/mini-dungeon), CC0. Não existem modelos desse pacote na cena jogável atual.

## Engine

Godot é software livre sob licença MIT. A licença da engine deve acompanhar a distribuição executável. Consulte [Godot — License](https://godotengine.org/license/) para os avisos de terceiros distribuídos com a engine.

## Interface

A tela é placa de pedra com cantoneira de ferro, em pixel, como nos jogos do primeiro PlayStation. As duas tabelas de itens (mochila e o que está em volta) ainda seguem a organização do Project Zomboid; nenhuma imagem dele foi copiada.

- **Moldura, botões, vãos e barras** (`assets/ui/moldura/*.png`): desenhados por `arte/fontes/gerar_ui.py`.
- **FundoGotica** (`assets/fontes/FundoGotica.ttf`): letra dos nomes de chefe e de região, feita por `arte/fontes/gerar_letra.py` a partir da Pirata One (© 2012 Rodrigo Fuenzalida e Nicolas Massi, SIL OFL 1.1).
- **Jacquard 24** (`assets/fontes/Jacquard24.ttf`): o título. © 2023 The Soft Type Project Authors, SIL OFL 1.1.
- **Grenze** (`assets/fontes/Grenze-*.ttf`): todo o resto do texto. © 2019 The Grenze Project Authors, SIL OFL 1.1.
- **Ícones dos itens e recipientes** (`assets/ui/icones/*.png`): renderizados a partir dos modelos originais do projeto por `tools/render_icons.gd`, com contorno escuro aplicado no próprio script. Regeneração: `godot --path jogo --rendering-driver opengl3 -s res://tools/render_icons.gd` (precisa de tela, real ou virtual).
- **Ícones de interface e silhueta corporal**: desenhos vetoriais originais em `scripts/ui/ui_icon.gd` e `scripts/ui/ui_body_figure.gd`.
- **Fonte Inter** (`assets/fontes/Inter-*.otf`), só para as setas e sinais que as outras não têm: © 2016-2023 The Inter Project Authors, [rsms/inter](https://github.com/rsms/inter), versão 4.0, licença SIL Open Font License 1.1. Texto completo em `assets/fontes/OFL.txt`; ele precisa acompanhar o jogo distribuído (já copiado para `outputs/linux/LICENCA-FONTE-INTER.txt`). A OFL permite embutir a fonte em software, inclusive comercial, desde que a fonte não seja vendida sozinha.

## Personagens

O aventureiro e o mercador antigo usam modelos do pacote [Characters PSX](https://elbolilloduro.itch.io/characters-psx), de Elbolilloduro, licença CC0 (conferida na página do autor em 14/10/2026), com o rig padrão do Mixamo. São montados por `../arte/fontes/personagem_psx/personagens.gd` (detalhes em `../arte/fontes/personagem_psx/LEIA-ME.md`).

| No jogo | Arquivo | Modelo do pacote |
| --- | --- | --- |
| Aventureiro | `assets/originais/aventureiro_psx.glb` | Refeito em 24/12/2026 (`heroi.py`); do pacote sobra só o esqueleto do `Character_16` |
| Mercador | `assets/regioes/bichos/mercador.glb` | Criação própria (`bichos_soltos.py`) |

Os cinco monstros das Cisternas foram refeitos em 24/12/2026 por `../arte/fontes/forja/originais.py` (corpo, cabeça e texturas próprios). Do pacote sobram só o esqueleto e as proporções dos ossos, guardados com as animações em `../arte/fontes/forja/base/`.

| No jogo | Arquivo | O que é |
| --- | --- | --- |
| Afogado (`corrompido`) | `assets/originais/afogado.glb` | Operário das cisternas inchado de água, com algas e cracas |
| Carniçal (`espreitador`) | `assets/originais/carnical.glb` | Seco, coluna saltada, boca rasgada, trapos de mortalha |
| Inchado (`brutamontes`) | `assets/originais/inchado.glb` | Barriga costurada, pústulas, braço direito maior |
| Carcereiro (`guardiao`, `carcereiro_mor`) | `assets/originais/carcereiro.glb` | Carrasco de capuz de saco, chaves e corrente no braço |
| Capataz (`chefe`) | `assets/originais/capataz.glb` | Couro e ferro, máscara de solda, ombreiras de caldeira, apito e lanterna |

Os modelos anteriores (o aventureiro e o corrompido próprios) continuam em `assets/originais/` e em `../arte/fontes/personagem_psx/origem_animacoes/`, fora do jogo.

## Armas

Todas são do projeto desde 24/12/2026. As cinco únicas saem de `../arte/fontes/forja/armas.py`; as outras 30, com a munição e a funda, de `armas_comuns.py`. Empunhadura na origem, ponta em +Y, fio em +X, em metros. O comprimento de cada uma está escrito no próprio script e a peça é ajustada para bater com ele, porque o alcance do golpe sai do modelo.

Arco longo e besta pesada usam o modelo do arco e da besta (`base`), maior (`escala_modelo`).

Os pacotes RPG Weapons (Binbun), Low Poly Weapon Pack (Kickin' It Studios) e 3D Fantasy Weapons Pack (Polyy) saíram do jogo. Os originais continuam em `../arte/fontes/pacotes/`.

## Objetos

Comida, remédios, ferramentas e tesouros (30 itens, `assets/itens/`) saem de `../arte/fontes/forja/itens.py`. O Fantasy Props MegaKit (Quaternius) saiu do jogo.

Os ícones saem dos próprios modelos, por `tools/render_icons.gd`.

## Efeitos visuais

Sangue, clarão de acerto, faíscas, golpe forte, poeira, fumaça e as chamas das tochas e da fogueira vêm do **Brackeys VFX Bundle** (CC0), que junta texturas de outros autores:

| Folha do jogo (`assets/vfx/`) | Original no pacote | Autor |
| --- | --- | --- |
| `sangue.png` | `predrawn/blood_impact_6x5.png` | CodeManu ([VFX Free Pack](https://codemanu.itch.io/vfx-free-pack)) |
| `impacto.png` | `predrawn/impact_white_6x4.png` | CodeManu |
| `golpe_forte.png` | `predrawn/big_hit_6x5.png` | CodeManu |
| `chama.png` | `flipbooks/flame_01_16x4.tga` | Thomas Iché ([flipbooks gratuitos da Unity](https://unity.com/blog/engine-platform/free-vfx-image-sequences-flipbooks)) |
| `fumaca.png` | `flipbooks/cloud_01_8x8.tga` | Thomas Iché |

As folhas foram recortadas, reduzidas para tamanho PSX (32 a 69 px por quadro) e remontadas por `../arte/fontes/vfx/preparar_vfx.py`, que lê os originais guardados em `../arte/fontes/vfx/originais/` (com o arquivo de licença e créditos do pacote). CC0 não exige crédito; mesmo assim os autores estão em `outputs/linux/CREDITOS.txt`.

## Pacotes recebidos

Recebidos em 14/10/2026. Os marcados **Em uso** já estão no jogo; o resto fica registrado para quando for usado. Em 15/10/2026 o dono do projeto autorizou o uso de tudo o que enviou. Isso não muda a licença de quem fez cada pacote: os marcados como **sem licença** ou **origem não identificada** precisam ter o autor e os termos confirmados antes de entrar na versão vendida na Steam.

| Pacote | Autor | Licença | Observação |
| --- | --- | --- | --- |
| PSX Dungeon | [Goblinatron](https://goblinatron.itch.io/psx-dungeon) | CC BY 4.0: créditos precisam citar "Goblinatron" | Kit PSX de masmorra; as texturas são três atlas (`Dungeon_Map`, `Doors_Map`, `CratesAndBarrels_Map`) |
| Characters PSX | [Elbolilloduro](https://elbolilloduro.itch.io/characters-psx) | CC0 | **Em uso**: aventureiro, e os esqueletos dos cinco monstros (seção "Personagens") |
| Fantasy Props MegaKit | [Quaternius](https://quaternius.com) | CC0 | Fora do jogo desde 24/12/2026. Versão gratuita |
| Universal Animation Library | Quaternius | CC0 | **Em uso**: parte das 43 animações (seção "Animações") |
| Brackeys VFX Bundle | Brackeys (texturas de Picster, Kenney, Thomas Iché, CodeManu) | CC0 | **Em uso** (seção "Efeitos visuais"). O resto (explosões, vórtice, anéis, magia) fica para quando a magia entrar |
| 3D Fantasy Weapons Pack | Polyy | CC0, **gerado por IA** | Fora do jogo desde 24/12/2026 |
| Victorian Study | FoxDev | Crédito a "FoxDev" em projetos comerciais | Mobília vitoriana |
| Models + 512 (props de masmorra) | desconhecido | **sem licença** | Não usar sem confirmar a origem |
| LowPolyDungeon_FBX | desconhecido | **sem licença** | Veio sem texturas |
| PSX Modular Medieval | **origem não identificada** | **sem licença no arquivo** | Kit de vila medieval PSX: 193 modelos (GLB e FBX) em paredes de reboco e pedra, pisos, vigas, telhados (azul, vermelho, palha), portas, janelas, escadas, trepadeiras e um mercado (barracas, barris, caixotes, cestos, comida). 9 texturas |

## Modelos provisórios

Só as armaduras ainda podem aparecer como **blocos** montados a partir do campo `blocks` de `data/itens.json` (`Visuals.blocks`), quando não há `assets/armas/<id>.glb` nem `assets/itens/<id>.glb`.

## Animações

Desde 24/12/2026 as do aventureiro saem de `../arte/fontes/forja/heroi_mixamo.py`: parado, andar, bloqueio, dano, morte e a maioria dos cortes e pancadas vêm do Sword and Shield Pack do Mixamo; correr, agachar, esquiva, dois socos, um corte e o porte de mãos livres vêm da Universal Animation Library. Os arquivos do Mixamo não podem ser redistribuídos soltos e não estão no repositório.

Desde 25/12/2026 as dos monstros de duas pernas e do mercador saem das mesmas capturas, por `../arte/fontes/forja/monstros_mixamo.py`. As dos bichos sem esqueleto são feitas por código em `scripts/systems/creature_visual.gd`.

De 16/10/2026 até então, todas as animações dos personagens saem de `../arte/fontes/personagem_psx/personagens.gd`, que as transfere para o rig do Mixamo:

- **Universal Animation Library** (Quaternius, CC0; arquivos e lista em `../arte/fontes/ual/`): parado, andar, correr, guarda, agachado, esquiva, dano, morte, soco e o mercador falando. Andar e parado dos monstros também.
- **Mixamo** (Adobe): o corte do sabre, `sword and shield slash (3)` do pacote Sword And Shield, baixado em 13/10/2026 pela conta Adobe do projeto. A [FAQ oficial da Adobe](https://helpx.adobe.com/creative-cloud/faq/mixamo-faq.html) permite usar personagens e animações do Mixamo em jogos pessoais e comerciais. Os FBX estão em `../arte/fontes/mixamo/`.
- **Poses escritas no projeto:** golpes de espada, adaga, florete, machado, maça, montante, foice, marreta, lança e alabarda, arco, besta, funda, bloqueio, a garra dos monstros e a pancada do capataz; e, desde 17/10/2026, o jeito de carregar cada tipo de arma (duas mãos, haste, besta, arco, mãos vazias) e os dedos fechados no cabo.

O acerto dos golpes segue essas animações (`scripts/systems/hitbox.gd`): a arma acerta o que toca no movimento.

## Sons

Cinco sons provisórios originais em `assets/audio/`, gerados localmente por `../arte/fontes/gerar_audio.py`. Não há gravações, músicas ou sons baixados de terceiros.

## Histórico das animações

Até 15/10/2026 o aventureiro usava nove ações feitas no rig próprio (`idle`, `guard`, `walk`, `run`, `attack`, `stab`, `dodge`, `hit`, `die`) e quatro animações do Mixamo (`slash (3)`, `attack (4)`, `impact`, `death`), adaptadas por `../arte/fontes/aplicar_mixamo.py`. Foram substituídas pelo conjunto acima.
