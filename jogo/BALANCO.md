# Balanço de combate

Revisão de 15/10/2026, depois do teste do dono do projeto com amigos:

- **Fôlego** (Bruno): todos os gastos pela metade (armas, objetos, talentos, esquiva, corrida, guarda) e recuperação 1,3× mais rápida. Regras em `data/proficiencias.json`, seção `folego`.
- **Delay** (Pedro, com o martelo): o corte geral para um terço tirava quase todo o delay. Agora cada arma tem o seu, pelo peso (`classe` em `data/itens.json`). As leves perderam cerca de um terço do delay que tinham antes do teste; as médias, cerca de 30%; as pesadas, só 10 a 15%. A esquiva volta na metade do delay depois do golpe.
- **Atordoamento em cadeia:** cada golpe atordoava e cancelava o ataque do monstro, e com golpes rápidos (ou o martelo sem delay) o monstro nunca atacava. Agora, depois de atordoado, o monstro fica firme por um tempo (`firmeza` em `data/inimigos.json`): os golpes ainda ferem, mas não cancelam o ataque. É preciso esquivar ou segurar na guarda.
- **Delay do peso** (pedido do Pedro, regra do dono do projeto): depois do golpe, cada kg da arma soma 0,1 s antes do próximo golpe (martelo, 6,5 kg: +0,65 s; espada, 2,4 kg: +0,24 s; soco conta como 1 kg). Esse tempo só impede golpear (e usar habilidades): o personagem anda normal e pode esquivar. Os danos foram reacertados depois disso, para as armas pesadas não perderem o lugar.
- **Danos:** as armas foram acertadas para um dano por segundo parecido, num alvo: de 24 a 33 com o delay do peso. Cada uma compensa o resto com outra vantagem: alcance (lanças, arco, besta), área (montante, martelo), sangramento (machado), armadura esmagada e atordoamento (maça, martelo) ou furtivo (adaga). Os monstros ganharam cerca de 25% de vida e um pouco de dano.

## Regras do tempo do golpe

- `windup` (preparo): do clique até o golpe acertar. Não mudou.
- `cooldown`: o golpe inteiro. Delay depois do golpe = `cooldown` − `windup`.
- Delay do peso: + `weight` × 0,1 s (`DungeonPlayer.DELAY_PER_KG`) até o próximo golpe, sem lentidão e sem travar a esquiva.
- Lentidão e trava de virar: 90% do `cooldown`.
- Esquiva: liberada em `windup` + metade do delay (`DungeonPlayer.DODGE_AFTER`). Esquivar corta a lentidão, mas o próximo golpe ainda espera o `cooldown`.
- A animação do golpe dura `windup` / `impacto`, para o golpe visível cair no fim do preparo.

## Acerto por toque (16/10/2026)

O golpe corpo a corpo deixou de ser uma área. Agora ele acerta quem a arma toca: a arma (ou o punho) é uma cápsula da empunhadura até a ponta do modelo, que segue a animação do golpe, e cada corpo é uma cápsula em pé. No momento do impacto o jogo repassa o movimento um pouco antes e um pouco depois e acerta quem a cápsula atravessou, na ordem em que tocou. O preparo atrás das costas não conta. Código em `scripts/systems/hitbox.gd`.

- **Alcance** de cada arma corpo a corpo é o que a ponta alcança no movimento, medido por `tools/medir_alcance.gd` e gravado em `range`. Ficou menor que os números antigos, que eram de uma área: a espada foi de 2,1 para 1,5 m, a lança de 3,2 para 2,4 m, o machado de 1,9 para 1,1 m. Contra um monstro, some o raio do corpo dele (0,4 m nos comuns).
- **Alvos** continua sendo o máximo por golpe, mas só conta quem a arma toca. A marreta acerta quem estiver onde a cabeça desce, não um círculo de 1,6 m.
- **Habilidades e talentos:** Braço longo e o talento Alcance esticam a ponta; Meia-lua e Varredura fazem o golpe contar por um trecho maior do movimento; Estrondo e Tremor engrossam a cabeça da marreta; o Corte giratório leva a lâmina à volta inteira.
- **Monstros** acertam com a garra (antebraço até além da mão) na animação de ataque, e se jogam para a frente no golpe (`lunge`, coluna "Bote"). Isso leva o toque até perto da distância em que decidem atacar (`reach`, coluna "Ataca a"). Recuar durante o preparo escapa. O capataz atacava a 2,4 m e passou para 2,2 m, com bote de 0,75 m. A pancada dele continua em área, avisada pelo anel vermelho.
- O sabre tinha o impacto marcado cedo demais (a lâmina passava atrás do ombro). O impacto foi para o momento em que a lâmina cruza a frente.
- **Pegada nova (17/10/2026):** a arma passou para dentro da mão fechada e as armas de duas mãos e as hastes ganharam jeito próprio de carregar. Os alcances foram medidos de novo e mudaram no máximo 0,1 m: adaga, faca e punhal 0,8 m; pique 2,8 m; sabre 2,0 m; montante 2,0 m; alfanje 1,5 m; machado de duas lâminas 1,6 m; picareta 1,3 m; foice 1,8 m (agora com a ceifada própria). A adaga ganhou uma estocada curta (o soco deixava a lâmina para cima) e a maça passa na frente com o braço esticado, para acertar o monstro logo à frente.

## Sequências (24/12/2026)

O ataque normal de cada arma corpo a corpo virou uma sequência de 2 a 4 golpes (`golpes` em `data/itens.json`), um por clique, com a animação, o passo e o tempo de cada um. O último é o finalizador: bate mais, empurra ou derruba, e demora para voltar. Não há mais ângulo, área nem número de alvos.

- **Dano por golpe** caiu e o ritmo subiu: a espada foi de 24 a cada 0,74 s para 19 + 16 + 26 em 1,62 s. O dano por segundo ficou uns 17% maior, porque agora é preciso encostar a arma em cada golpe e ficar perto até o fim da sequência.
- **Delay do peso** (0,1 s por kg) só vale depois do último golpe.
- **Fôlego** por golpe menor: sem parar, um fôlego cheio dura de 17 a 20 s com armas leves e médias e perto de 30 s com as pesadas.
- **Atravessar** (`corte`): quem a arma toca depois do primeiro leva essa parte do dano, de novo a cada corpo.
- **Derrubar e puxar:** valem até em monstro firme, mas ele resiste a outro tombo por 2,5 s depois de levantar. Guardas do fundo não caem.
- As regras de tempo e a parte de "Alvos" das seções acima são de antes disso.

## Martelo do Ferreiro (25/12/2026)

O martelo que põe fogo saiu do Fundidor e passou para o Ferreiro, que agora luta com ele na mão. Cai do primeiro Ferreiro da partida.

- **Martelo:** como dá para ter antes do chefe, bate menos (33 → 30 de dano, 7 → 7,5 de fôlego) e queima mais (7 → 8 por segundo; quem morre queimando explode com 30, eram 26).
- **Ferreiro:** 198 → 230 de vida e mais experiência (75 → 85).
- **Fundidor:** no lugar da arma, deixa 60 vinténs, 3 ametistas e 2 pomadas.

A picareta de guerra saiu do jogo, com a proficiência, a habilidade Quebra-casca e o objeto Bico de corvo.

## Tabela (domínio 1, sem talentos nem habilidades, monstros do 1º andar)

Gerada por `tools/tabela_balanco.py` (rodar da pasta `jogo/`). "Ciclo" é a sequência inteira com o delay do peso. "Dura" é quanto tempo um fôlego cheio aguenta sem parar. As colunas dos monstros dizem quantos golpes e quanto tempo até derrubar.

| Arma | Sequência | Alcance | Preparo | Ciclo | DPS | DPS blind. | Fôlego | Dura | Atravessa | Corr. | Espr. | Guard. | Brut. | Chefe |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| sword | 19+16+26 | 1.5 | 0.20 | 1.62 | 38 | 38 | 5.0 | 19 s | 80% | 6 (2.6 s) | 4 (1.8 s) | 8 (3.8 s) | 12 (5.9 s) | 35 (18.4 s) |
| spear | 21+17+30 | 2.4 | 0.27 | 2.11 | 32 | 32 | 6.5 | 20 s | 65% | 5 (2.9 s) | 3 (1.3 s) | 7 (4.5 s) | 10 (6.6 s) | 31 (21.4 s) |
| espada_guarda | 20+18+28 | 1.5 | 0.21 | 1.74 | 38 | 38 | 5.5 | 19 s | 80% | 5 (2.4 s) | 3 (1.1 s) | 8 (4.1 s) | 11 (5.8 s) | 33 (18.5 s) |
| lanca_longa | 26+38 | 2.7 | 0.32 | 2.00 | 32 | 32 | 9.0 | 27 s | 75% | 4 (3.1 s) | 3 (2.3 s) | 6 (5.1 s) | 8 (7.1 s) | 22 (21.1 s) |
| adaga | 9+7+7+15 | 1.1 | 0.12 | 1.28 | 30 | 30 | 2.5 | 17 s | 80% | 11 (3.2 s) | 8 (2.2 s) | 17 (5.3 s) | 24 (7.3 s) | 73 (23.2 s) |
| katana | 15+12+24 | 1.5 | 0.16 | 1.33 | 38 | 38 | 4.0 | 17 s | 85% | 6 (2.2 s) | 4 (1.5 s) | 10 (4.2 s) | 13 (5.5 s) | 42 (18.2 s) |
| montante | 32+29+45 | 2.0 | 0.42 | 3.09 | 34 | 34 | 8.0 | 30 s | 90% | 3 (2.0 s) | 3 (2.0 s) | 5 (4.2 s) | 7 (6.6 s) | 21 (20.5 s) |
| machado | 17+15+26 | 1.3 | 0.25 | 1.94 | 35 | 35 | 6.0 | 18 s | 70% | 6 (3.2 s) | 4 (2.2 s) | 9 (5.1 s) | 12 (7.1 s) | 37 (23.5 s) |
| maca | 21+18+32 | 1.3 | 0.25 | 2.06 | 34 | 51 | 6.5 | 18 s | 70% | 5 (2.8 s) | 3 (1.3 s) | 5 (2.8 s) | 7 (4.4 s) | 21 (13.7 s) |
| martelo | 42+57 | 1.7 | 0.55 | 2.93 | 34 | 44 | 13.5 | 27 s | 85% | 3 (3.5 s) | 2 (1.7 s) | 3 (3.5 s) | 4 (4.6 s) | 12 (16.3 s) |
| alabarda | 25+24+35 | 2.5 | 0.33 | 2.74 | 31 | 31 | 7.5 | 27 s | 75% | 4 (3.1 s) | 3 (1.7 s) | 6 (4.5 s) | 9 (7.2 s) | 26 (22.9 s) |
| arco | 18 | 14.0 | 0.35 | 0.75 | 24 | 24 | 5.0 | 63 s |  | 6 (4.1 s) | 4 (2.6 s) | 9 (6.3 s) | 13 (9.3 s) | 39 (28.9 s) |
| besta | 43 | 16.0 | 0.25 | 1.80 | 24 | 24 | 4.0 | sem fim |  | 3 (3.8 s) | 2 (2.0 s) | 4 (5.6 s) | 6 (9.2 s) | 17 (29.1 s) |
| espada_curta | 16+13+13+21 | 1.3 | 0.17 | 1.63 | 38 | 38 | 3.5 | 18 s | 80% | 7 (2.4 s) | 5 (1.8 s) | 11 (4.1 s) | 15 (5.7 s) | 45 (18.1 s) |
| espada_larga | 22+21+34 | 1.6 | 0.24 | 2.06 | 37 | 37 | 6.5 | 19 s | 85% | 5 (2.8 s) | 3 (1.3 s) | 7 (4.4 s) | 9 (5.4 s) | 28 (18.8 s) |
| florete | 15+12+26 | 1.8 | 0.16 | 1.29 | 41 | 41 | 3.5 | 18 s | 50% | 6 (2.1 s) | 4 (1.5 s) | 9 (3.4 s) | 13 (5.3 s) | 41 (17.3 s) |
| alfanje | 17+14+20 | 1.4 | 0.16 | 1.34 | 40 | 40 | 4.0 | 18 s | 85% | 6 (2.2 s) | 4 (1.5 s) | 10 (4.2 s) | 13 (5.5 s) | 42 (18.3 s) |
| espadao | 35+35+52 | 1.9 | 0.45 | 3.43 | 36 | 36 | 9.0 | 29 s | 90% | 3 (2.2 s) | 2 (1.3 s) | 4 (3.9 s) | 6 (5.6 s) | 18 (19.3 s) |
| faca | 9+7+7+13 | 1.0 | 0.10 | 1.10 | 33 | 33 | 2.0 | 17 s | 80% | 12 (3.0 s) | 8 (1.9 s) | 18 (4.7 s) | 25 (6.7 s) | 78 (21.3 s) |
| punhal | 11+10+21 | 1.1 | 0.13 | 1.12 | 39 | 39 | 3.0 | 17 s | 80% | 8 (2.6 s) | 6 (1.8 s) | 12 (4.1 s) | 16 (5.7 s) | 51 (18.6 s) |
| maca_cravos | 19+16+27 | 1.3 | 0.25 | 1.98 | 34 | 47 | 6.5 | 18 s | 70% | 6 (3.2 s) | 4 (2.2 s) | 6 (3.2 s) | 8 (4.7 s) | 25 (16.1 s) |
| estrela | 25+38 | 1.4 | 0.31 | 1.86 | 34 | 51 | 8.5 | 29 s | 80% | 4 (2.8 s) | 3 (2.2 s) | 4 (2.8 s) | 5 (4.0 s) | 16 (14.0 s) |
| malho | 51+71 | 1.8 | 0.66 | 3.73 | 33 | 46 | 18.0 | 29 s | 90% | 2 (2.0 s) | 2 (2.0 s) | 2 (2.0 s) | 3 (4.4 s) | 9 (15.6 s) |
| martelo_guerra | 30+27+44 | 1.5 | 0.38 | 2.84 | 35 | 50 | 8.5 | 18 s | 80% | 3 (1.9 s) | 3 (1.9 s) | 4 (3.2 s) | 5 (3.9 s) | 15 (13.2 s) |
| machado_duplo | 27+27+40 | 1.6 | 0.38 | 2.98 | 38 | 38 | 8.0 | 27 s | 80% | 4 (3.4 s) | 3 (1.9 s) | 6 (4.9 s) | 8 (7.0 s) | 23 (21.9 s) |
| tridente | 20+17+28 | 2.0 | 0.28 | 2.18 | 30 | 30 | 7.0 | 18 s | 75% | 5 (3.0 s) | 3 (1.4 s) | 8 (5.2 s) | 11 (7.4 s) | 33 (23.2 s) |
| foice | 28+25+39 | 1.7 | 0.40 | 2.88 | 36 | 36 | 7.0 | 27 s | 90% | 4 (3.3 s) | 3 (1.9 s) | 6 (4.8 s) | 8 (6.9 s) | 23 (21.3 s) |
| arco_longo | 26 | 18.0 | 0.45 | 1.01 | 26 | 26 | 6.5 | 72 s |  | 4 (3.5 s) | 3 (2.5 s) | 6 (5.5 s) | 9 (8.5 s) | 27 (26.7 s) |
| besta_pesada | 62 | 18.0 | 0.30 | 2.60 | 24 | 24 | 5.0 | sem fim |  | 2 (2.9 s) | 2 (2.9 s) | 3 (5.5 s) | 4 (8.1 s) | 12 (28.9 s) |
| funda | 12 | 11.0 | 0.30 | 0.52 | 23 | 23 | 4.0 | 20 s |  | 9 (4.5 s) | 6 (2.9 s) | 13 (6.5 s) | 19 (9.7 s) | 59 (30.5 s) |
| maca_carcereiro | 19+16+17+32 | 1.5 | 0.25 | 2.39 | 40 | 54 | 5.5 | 18 s | 75% | 5 (2.6 s) | 4 (1.6 s) | 6 (3.1 s) | 8 (4.0 s) | 24 (13.6 s) |
| malho_capataz | 48+46+72 | 1.7 | 0.64 | 4.76 | 35 | 49 | 13.5 | 27 s | 92% | 3 (3.0 s) | 2 (1.8 s) | 3 (3.0 s) | 3 (3.0 s) | 10 (14.9 s) |
| montante_abade | 33+28+31+50 | 2.0 | 0.42 | 3.66 | 39 | 39 | 6.5 | 30 s | 92% | 4 (2.5 s) | 3 (1.8 s) | 5 (4.1 s) | 7 (5.4 s) | 20 (17.2 s) |
| foice_prioresa | 30+26+27+45 | 1.7 | 0.40 | 3.50 | 40 | 40 | 6.0 | 26 s | 92% | 4 (2.5 s) | 3 (1.7 s) | 5 (3.9 s) | 8 (6.0 s) | 23 (19.2 s) |
| martelo_fornalha | 30+27+28+45 | 1.5 | 0.38 | 3.44 | 38 | 53 | 7.5 | 17 s | 85% | 4 (2.5 s) | 3 (1.7 s) | 4 (2.5 s) | 5 (3.8 s) | 16 (12.8 s) |
| (punhos) | 6+5+5+10 | 1.0 | 0.13 | 1.31 | 20 | 20 | 2.5 | 19 s | 60% | 16 (4.9 s) | 11 (3.2 s) | 24 (7.5 s) | 34 (10.8 s) | 107 (34.6 s) |

| Monstro | Vida | Dano | Preparo | Firmeza | Ataca a | Bote |
| --- | --- | --- | --- | --- | --- | --- |
| corrompido | 100 | 18 | 0.65 | 1.2 | 1.8 m | 0.00 m |
| guardiao | 156 | 26 | 0.85 | 1.6 | 1.8 m | 0.00 m |
| espreitador | 65 | 12 | 0.45 | 0.9 | 1.8 m | 0.00 m |
| brutamontes | 219 | 32 | 1.00 | 2.0 | 1.8 m | 0.00 m |
| chefe | 700 | 30 | 0.90 | — | 2.2 m | 0.00 m |
| sanguessuga | 30 | 9 | 0.42 | 0.5 | 4.2 m | 0.00 m |
| carcereiro_mor | 430 | 24 | 0.80 | — | 2.1 m | 0.00 m |
| ossada | 78 | 15 | 0.60 | 0.8 | 1.8 m | 0.00 m |
| arqueiro | 51 | 13 | 0.90 | 0.6 | 10.0 m | 0.00 m |
| cavaleiro | 174 | 24 | 0.85 | 1.8 | 1.8 m | 0.00 m |
| carpideira | 75 | 11 | 1.10 | 0.7 | 9.0 m | 0.00 m |
| abade | 520 | 22 | 0.85 | — | 2.3 m | 0.00 m |
| prioresa | 760 | 22 | 0.80 | — | 2.5 m | 0.00 m |
| fuligem | 76 | 16 | 0.50 | 0.7 | 1.8 m | 0.00 m |
| brasa | 38 | 12 | 0.70 | 0.5 | 8.5 m | 0.00 m |
| fundido | 213 | 30 | 1.00 | 2.4 | 1.8 m | 0.00 m |
| ferreiro | 230 | 31 | 0.90 | 1.9 | 1.8 m | 0.00 m |
| fundidor | 500 | 23 | 1.00 | — | 2.4 m | 0.00 m |
| forneiro | 780 | 23 | 0.90 | — | 2.8 m | 0.00 m |
| mimico | 124 | 24 | 0.55 | 1.2 | 4.6 m | 0.00 m |
| caranguejo | 114 | 19 | 0.75 | 1.5 | 1.9 m | 0.00 m |
| tecela | 90 | 17 | 0.60 | 0.9 | 7.5 m | 0.00 m |
| artilheiro | 106 | 24 | 1.05 | 1.0 | 11.0 m | 0.00 m |

O chefe passou de 560 para 500 de vida depois do delay do peso. Por andar, os monstros ganham +30% de vida e +15% de dano. Cada nível de domínio dá +4% de dano e −2% de fôlego (até −30%).

## Ainda em aberto

- Os números são de planilha. Falta jogar de novo e ver se o 1º andar ficou no ponto, sem estar fácil nem frustrante.
- As armas pesadas ficaram com dano por segundo um pouco abaixo da espada num alvo só, porque acertam vários e atordoam. Se ainda parecerem fracas jogando, o primeiro ajuste é o dano delas.
- Com o acerto por toque, as armas curtas (adaga, faca, punhal, maça, machado) precisam chegar a menos de 1,5 m do monstro, quase o alcance da garra. Se ficarem arriscadas demais jogando, dá para subir o dano delas ou dar um passo à frente no golpe (`dash`).
