# Fundo

Dungeon crawler de sobrevivência com cara de PlayStation 1, feito na Godot 4.7.

São nove andares até quem alimenta o fogo. Você desce pelas **Cisternas**, pelo **Ossário** e pelas **Fornalhas** com uma mochila, um pouco de comida e uma arma. Cada labirinto é diferente, cada andar tem um guarda, e cada guarda derrotado deixa uma relíquia que muda o seu jeito de lutar. Se o aventureiro morrer, o próximo começa do zero, mas lembra o mapa que você já explorou.

![O Forneiro, no 9º andar](revisao/reforma/05-forneiro.jpg)

## Baixar e jogar

Não precisa instalar nada: o jogo inteiro vai dentro do executável.

| Sistema | Download | Como abrir |
|---|---|---|
| Windows (64 bits) | [Fundo-windows.zip](https://github.com/Louzada-git/Dungeon-Crawler/raw/main/downloads/Fundo-windows.zip) (85 MB) | Extraia (botão direito → **Extrair tudo**) e abra `Fundo.exe`. Se o Windows avisar que o programa não é conhecido, clique em **Mais informações → Executar assim mesmo**. |
| Linux (64 bits) | [Fundo-linux.tar.xz](https://github.com/Louzada-git/Dungeon-Crawler/raw/main/downloads/Fundo-linux.tar.xz) (66 MB) | Extraia e abra `linux/Fundo.x86_64`. Se não abrir com dois cliques: `chmod +x Fundo.x86_64` e `./Fundo.x86_64`. |

Precisa de placa de vídeo com OpenGL 3.3. O jogo é em português. Os créditos e as licenças vão junto nos dois pacotes.

## O que tem no jogo

**A descida**
- Três regiões com três andares cada, com cenário, luz, som e monstros próprios. Andares de 9 a 18 salas.
- Um guarda em cada andar e um chefe no fim de cada região: o Capataz, a Prioresa dos Ossos e o Forneiro.
- Dois finais. Quem não quiser parar no 9º andar continua nos andares **sem fundo**, que crescem até centenas de salas.
- Salas com cantos cortados, colunas, tanques de água, valas de ossos e poças de lava.
- Emboscadas em que as grades sobem, altares de sangue, fontes, lápides com a história e um mercador por andar.
- Armadilhas de espinhos e de fogo, que também ferem os monstros.
- Barris, caixotes, vasos e urnas quebram e às vezes guardam alguma coisa.

**Relíquias**
- 30 relíquias que valem até a morte, também no mercador, em baús e em monstros. O guarda deixa três para você escolher uma; o altar oferece duas em troca de vida máxima.

**Sobrevivência**
- Fome, fôlego, carga da mochila e ferimentos que sangram até você tratar com bandagens ou unguento.
- O abrigo do 1º andar é o único lugar seguro. O jogo salva sozinho a cada escada, e você salva quando quiser, menos com um monstro atrás de você.
- 92 itens: comida, bebida que devolve fôlego, curativos, armaduras leves e pesadas, gazuas, chave-mestra, mapa do andar e tesouros para vender.

**Combate**
- 36 armas, cada uma com seu jeito: espadas, sabre e alfanje cortam, lanças, pique, alabarda e tridente estocam em linha, maças, marretas e martelos esmagam (e furam armadura), machados e lâminas serrilhadas fazem sangrar, adagas matam quem não te viu, e arcos, bestas e funda atiram munição que dá para recolher (flechas de osso, de ponta larga, virotes pesados…).
- Hitbox de verdade: a forma da arma acompanha a animação quadro a quadro, e só apanha quem ela encosta, na hora em que encosta. A lâmina ou a cabeça bate forte, o cabo bate fraco. Vale também para garras, línguas, investidas e pancadas dos monstros.
- Sequência de golpes: cada arma tem a sua, de 2 a 4 passos, e o último é o mais forte. Clicar no meio de um golpe já guarda o próximo, e a esquiva corta a recuperação.
- Aparo perfeito: erga a guarda bem na hora do golpe e o monstro perde o equilíbrio.
- Arma pesada bate forte e segura depois do último golpe: cada kg soma 0,1 s.
- Guarda com o botão direito, esquiva, corrida, andar agachado e ataque furtivo.
- 23 tipos de monstro e guarda, cada um com mais de um golpe: a sanguessuga salta, o casca-funda anda de lado e se esconde na casca, o baú faminto finge ser baú, a tecelã prende com teia, a ossada se levanta se você não terminar com ela, o cavaleiro segura golpes no escudo, a carpideira levanta os mortos, a fuligem estoura quando cai, o artilheiro joga bombas de longe.
- Cinco armas únicas: a que o guarda carrega cai com ele na primeira vez, cada uma com um efeito que as comuns não têm.
- Guardas com listas de golpes: investida, leque, onda no chão, chuva, invocação.

**Personagem**
- No começo você distribui 25 pontos entre Força, Vigor, Agilidade e Destreza e escolhe a arma inicial (ou começa de punhos).
- Proficiências que sobem com o uso, no estilo de Oblivion, em três grupos: Combate, Furtividade e Sobrevivência. Os ramos dão talentos a partir do nível 5.
- 28 técnicas, cada uma com movimento próprio (giro completo, salto, puxão, varrida que derruba, corte recuando, resposta depois do aparo, arremesso da lâmina…), e objetos encaixados que mudam a técnica. A ordem dos objetos importa, e as teclas são você quem escolhe.
- Barra rápida de 1 a 9 com qualquer item.

**Visual**
- Filtro PSX em três níveis: desligado, leve (deixa ver as texturas) e forte (o PS1 de verdade).
- Modelos esculpidos e texturas pintadas a partir do relevo, que reagem à luz da tocha.
- Câmera isométrica ou em terceira pessoa, à sua escolha.
- A arma fica na mão fechada, e cada tipo é carregado do seu jeito: duas mãos no cabo, haste de pé, arco na mão esquerda, besta na cintura, braços soltos de mãos vazias.
- Sangue, faíscas, poeira, fumaça e tochas com chama animada.

| | |
|---|---|
| ![As Cisternas](revisao/reforma/02-cisternas.jpg) | ![O Ossário](revisao/reforma/03-ossario.jpg) |
| As Cisternas | O Ossário |
| ![As Fornalhas](revisao/reforma/04-fornalhas.jpg) | ![A mochila aberta](revisao/reforma/06-reliquias.jpg) |
| As Fornalhas | A mochila |
| ![Aventureiro e monstros das Cisternas](revisao/reforma/07-bichos.jpg) | ![Uma sequência de três golpes](revisao/reforma/09-sequencia.jpg) |
| Aventureiro e monstros das Cisternas | Três golpes, cada um acertando quando a lâmina chega |

## Controles

| Ação | Controle |
|---|---|
| Mover | WASD ou setas |
| Atacar | Botão esquerdo |
| Mirar / guarda | Segurar botão direito |
| Correr | Shift |
| Esquivar | Espaço |
| Andar agachado | C |
| Interagir / abrir baú / arrombar / loja | E |
| Inventário | I ou Tab |
| Mapa explorado | M (no mapa: roda dá zoom, arrastar move, duplo clique centraliza) |
| Saúde | H |
| Barra rápida (qualquer item) | 1 a 9 |
| Proficiências | P |
| Habilidades: montar e trocar teclas | T |
| Habilidades: usar | Q, R, F, G (ou as que você escolher) |
| Câmera isométrica ou terceira pessoa | Esc → Câmera |
| Aproximar / afastar câmera | Roda do mouse |
| Terceira pessoa: soltar o cursor | Segurar Alt |
| Pausar | Esc |
| Ver as hitboxes (curiosidade e teste) | F3 |
| Salvar | F5 |

### Com controle

É só ligar o controle e apertar um botão: as dicas na tela mudam sozinhas para ele. Mexer no mouse ou no teclado volta. Os nomes abaixo são os do Xbox; no de PlayStation e no de Nintendo, o jogo mostra os botões deles.

| Ação | Botão |
|---|---|
| Andar | Analógico esquerdo (pela metade, anda devagar) |
| Correr | L3 |
| Atacar | RT (segurar emenda os golpes) |
| Mirar / guarda | LT |
| Apontar o golpe, ou virar a câmera em terceira pessoa | Analógico direito |
| Esquivar | A |
| Interagir | X |
| Andar agachado | R3 |
| Habilidades | RB, LB, Y e B |
| Escolher e usar um item da barra | Direcional para os lados e para cima |
| Mapa | Direcional para baixo |
| Mochila | View |
| Trocar de janela (mochila, habilidades, proficiências, saúde, mapa) | LB e RB, com uma janela aberta |
| Pausa | Menu |

A vibração desliga na pausa.

## Primeiros passos

1. Monte o aventureiro: distribua os pontos e escolha a arma.
2. No abrigo, pegue o que precisar dos baús e veja o que o mercador vende. Comida e bandagens ocupam a barra rápida desde o começo.
3. Explore o andar. Chegue agachado (C) em monstros que ainda não te viram para um ataque furtivo.
4. Chegue perto o bastante para a arma encostar, e recue quando o monstro preparar a garra. Sem fôlego, você não esquiva nem segura a guarda. Desconfie de um baú que se mexe.
5. O guarda fica na sala mais distante, e as grades fecham quando a luta começa. Derrote-o, escolha uma relíquia e desça.
6. Se ele correr na sua direção, saia da frente: batendo na parede, ele fica tonto.

## Rodar pelo código

1. Instale a [Godot 4.7.2](https://godotengine.org/download/).
2. Abra `jogo/project.godot` e aperte F5.

Testes automáticos (da pasta `jogo/`):

```
godot --headless --path . -- --test
godot --headless --path . -- --test-labirinto --seed=777
godot --headless --fixed-fps 60 --path . -s res://tests/descida_test.gd -- --seed=777
godot --headless --fixed-fps 60 --path . -s res://tests/hitbox_test.gd
godot --headless --fixed-fps 60 --path . -s res://tests/monstros_test.gd
godot --headless --fixed-fps 60 --path . -s res://tests/tecnicas_test.gd -- --integrado
godot --headless --path . -s res://tests/fluidez_test.gd
```

O primeiro testa o mundo fixo (combate, inventário, save, HUD, habilidades, câmera…), o segundo testa o labirinto gerado, e o terceiro percorre a descida inteira: monstros, guardas, relíquias, emboscadas e o final. `tests/partida_bot.gd` joga a descida inteira sozinho, à procura de travas, e `tests/bot_sim.gd` põe um lutador automático contra cada monstro para medir o equilíbrio. Para gerar os executáveis, use os presets **Linux** e **Windows** de `jogo/export_presets.cfg`, e depois `./empacotar.sh` para montar os pacotes.

## Estrutura

| Pasta | O que tem |
|---|---|
| `jogo/` | Projeto da Godot: cenas, scripts, dados em JSON e assets. O mapa do código está em `jogo/ARQUITETURA.md`, e os números de armas e monstros em `jogo/BALANCO.md`. |
| `jogo/data/` | Itens, monstros, proficiências, habilidades, saque, efeitos e textos. Dá para balancear o jogo sem mexer no código. |
| `outputs/` | Guia do jogador com as novidades de cada versão (`LEIA-ME.md`) e o registro dos testes (`VERIFICACAO.md`). |
| `downloads/` | Os pacotes para Windows e Linux. |
| `arte/` | Fontes da arte e os scripts que preparam modelos, texturas e efeitos. |
| `revisao/` | Capturas de tela de cada etapa. |

## Créditos

Engine: [Godot](https://godotengine.org/) (MIT). Fontes: Grenze, Jacquard 24, uma letra gótica feita a partir da Pirata One, e [Inter](https://github.com/rsms/inter) para os sinais (todas SIL OFL 1.1).

| Asset | Autor | Licença |
|---|---|---|
| Esqueleto e proporções do aventureiro e dos cinco monstros das Cisternas (Characters PSX) | [Elbolilloduro](https://elbolilloduro.itch.io/characters-psx) | CC0 |
| Animações do aventureiro (Universal Animation Library) | [Quaternius](https://quaternius.com) | CC0 |
| Animações do aventureiro (Sword and Shield Pack) | [Mixamo](https://www.mixamo.com), Adobe | termos do Mixamo |
| Rig dos personagens e parte de um golpe antigo | [Mixamo](https://www.mixamo.com/) (Adobe) | Termos do Mixamo |
| Efeitos visuais (Brackeys VFX Bundle) | Brackeys, com texturas de CodeManu e Thomas Iché | CC0 |

Personagens, monstros, armas, armaduras, itens, cenário, texturas, parte das animações de golpe e sons são arte própria, feita por código em `arte/fontes/forja/` e `arte/fontes/gerar_audio.py`. A lista completa, com o modelo de origem de cada item, está em `jogo/ASSETS.md`.

## Licença

O código e a arte própria ainda não têm licença pública: dá para ver e jogar, mas não reaproveitar sem autorização. Os assets de terceiros seguem a licença de cada autor (tabela acima).
