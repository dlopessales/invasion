# CLAUDE.md — Last Invasion

Contexto para qualquer assistente (ou para mim mesmo daqui a meses) retomar este
projeto. Foca no que **não** é óbvio lendo o código: as decisões, as fronteiras
e as armadilhas que já custaram tempo.

O `README.md` documenta cada sistema em detalhe. Este arquivo é o mapa mental.

---

## O que é

Jogo de sobrevivência isométrico 3D em **Godot 4 + GDScript**, temática de
invasão alienígena. Estilo Project Zomboid: o jogador é uma presa, não um herói.
Os pilares são **vulnerabilidade**, **simulação profunda** e **permadeath com
peso**. Solo hoje, mas projetado para coop desde o primeiro dia.

Arte é placeholder (primitivas). Será terceirizada depois; nada no código deve
assumir assets específicos.

---

## A regra de ouro: simulação vs apresentação

Esta é a decisão mais importante do projeto. Toda mudança passa por ela.

- **`sim.gd` é a VERDADE.** Todo estado do mundo vive num `WorldState`, que é
  dado puro. O servidor é o único que o altera, e só dentro do `step()`, a cada
  tick fixo (10/s).
- **O cliente só DESENHA e manda COMANDOS.** Nunca altera o estado direto. Input
  vira um comando (intenção); quem resolve é o `step()`.
- **No solo, servidor e cliente vivem no mesmo processo.** No coop, `submit()`
  vira RPC. É só isso que muda — por isso a fronteira tem que ser respeitada.

**Como decidir de que lado uma coisa fica:** a fronteira não é sobre o que a
coisa *é*, é sobre o que ela *decide*. Enquanto algo é puramente visual, mora no
cliente. No instante em que vira jogabilidade (afeta o mundo, a IA, o resultado),
migra para o Sim. Já aconteceu duas vezes:

- O **cone de visão** nasceu no cliente (efeito visual). Quando o lock de alvo
  passou a depender dele, virou jogabilidade e mudou para o Sim (`sight()`,
  `can_see()`). O cliente hoje só consulta.
- A **trilha de sangue** ainda está no cliente. Se um dia o alien rastrear
  sangue, ela migra — porque passa a afetar o mundo.

**Comandos são discretos, não contínuos, sempre que possível.** Lock de alvo era
`SetLockCommand` ("travei no alien 3"), uma mensagem. Quando virou mira de mouse,
virou ângulo contínuo — custo de rede real no coop. A mitigação foi quantizar
(`AimCommand` só quando o ângulo muda >1.5°). Pense nisso antes de criar comando
que dispara todo frame.

---

## Arquivos

| Arquivo | Papel |
|---|---|
| `sim.gd` | Dados (`WorldState` e cia.), Commands e criação do mundo. `class_name Sim` — API pública, referenciada como `Sim.X` pelo resto do projeto. ~1560 linhas. |
| `sim_needs.gd` | `SimNeeds` — necessidades, sono, lanterna, sentar, pulo, movimento, escada. |
| `sim_combat.gd` | `SimCombat` — golpe, guarda, resolução de dano, montagem de construção (`abort_build`). |
| `sim_alien.gd` | `SimAlien` — percepção e comportamento do alien. |
| `game_server.gd` | Autoload `GameServer`. Tick fixo, dono do estado e `submit()`. |
| `game_client.gd` | Input, interpolação, câmera, e desenha tudo. ~1600 linhas. |
| `hud.gd` | HUD (layer 1), tela de morte, vinheta de sangue. |
| `inventory_ui.gd` | Inventário em grade (I/Tab, ESC). Layer 2. |
| `build_ui.gd` | Menu de construção (B), aviso de receita, barra de montagem. Layer 3. |
| `survivor_body.gd` | Boneco placeholder (grupos Quadril/Pernas, pose sentada). |
| `vision_overlay.gdshader` | Realça o cone de visão (embaça fora dele). |
| `wall.gdshader` | Buraco local no personagem. **Só a mata usa hoje.** Não apagar. |

---

## Setup que não está no código

- **Input Map:** `move_left/right/up/down` (WASD), `sprint` (Shift), `sleep` (R),
  `pickup` (E), `drop` (Q), `flashlight` (F), `jump` (Espaço), `sit` (C).
  Botões do mouse, B, I, Tab, ESC, teclas 1-5 são lidos direto do evento.
- **Autoload:** `GameServer` → `game_server.gd`. Escolher o arquivo ANTES de
  clicar Add, senão o path fica vazio e falha em silêncio.
- **Main Scene:** `res://main.tscn`.
- **Cena `main.tscn`:** Main (Node3D, `game_client.gd`) com Ground (PlaneMesh
  **70×70**), Player (`survivor_body.gd`), Camera3D, DirectionalLight3D, e os
  CanvasLayers HUD / InventoryUII / BuildUI.
- **Câmera:** configurada por CÓDIGO (`CAMERA_YAW/PITCH/DIST` no cliente). Os
  valores da cena são sobrescritos no `_ready()` — de propósito, senão posição e
  rotação ficam incoerentes e o player sai do centro.
- **Display:** Full Screen; Stretch Mode `canvas_items`; Aspect `expand`. Fundo
  além do chão é PRETO.

---

## Armadilhas de GDScript (todas já morderam)

1. **Inferência de tipo com `:=`.** Valor vindo de `Array`/`Dictionary`, ou de
   parâmetro sem tipo (as classes internas passam `WorldState`/`Alien` como `s`/`a`
   sem tipo), é **Variant**. `:=` não infere e o parse quebra. Use
   `var x: Tipo = ...`. Foi o erro mais recorrente do projeto.
2. **Nome de classe interna não pode colidir com nativa.** `Tree` é reservado
   (controle de UI do Godot) → viramos `Foliage`. Antes de nomear uma classe,
   confira se não existe nativa.
3. **Material transparente não escreve profundidade** e é ordenado pelo centro
   do objeto. Uma parede longa com alpha 1.0 mas marcada como transparente é
   desenhada por cima de um alien à frente dela. Solução: `_set_transparency()`
   liga o alpha SÓ durante o fade; opaco no caso comum. Vale para paredes, copas
   e o alien.
4. **`@warning_ignore("integer_division")`** nas divisões inteiras intencionais.
5. **Meus scripts de edição já duplicaram uma linha** (`func x():func x():`),
   reportado pelo Godot como "Standalone lambdas cannot be accessed". Se aparecer
   erro estranho de lambda/função, procure concatenação.

---

## Convenções do mundo (TRAVADAS — passar pro artista)

1 unidade = 1 metro. Sobrevivente adulto = 1.8u. Modelo olha para **-Z**. Origem
entre os pés. Grid de 1m. Um andar = `FLOOR_HEIGHT` = 2.8u.

---

## Sistemas implementados

Necessidades (fome/sede/cansaço/vida) · movimento 360° com sprint · sono ·
colisão dentro do Sim (não usa CharacterBody3D, quebraria o coop) · itens por
peso · ciclo dia/noite + lanterna com bateria · alien (percebe por luz, visão em
cone, som; paredes e troncos bloqueiam; persegue com memória) · morte/permadeath
com estatísticas · sangue via **fila de eventos** · combate completo (golpe com
compromisso, guarda direcional, contra-ataque, telegrafo do alien com preparação
de 0.5s) · cone de visão do jogador + shader · lock→mira livre · pulo +
obstáculos baixos · sentar (gira o corpo com o mouse) · floresta (troncos
bloqueiam linha de visão) · receitas por descoberta + construção com prévia e
montagem por tempo · escada de altura contínua até o 2º andar (piso +
paredes, ainda sem telhado nem vão próprio — ver nota abaixo) · porta e
três janelas alternáveis com "E" (`Sim.InteractCommand`), folha animada na
dobradiça (`_opening_pivots` no cliente), cada janela sentada sobre um muro
baixo (parapeito) sempre sólido · subsolo (`level -1`) com escada própria
descendo do térreo e escuridão total fora do cômodo — ver nota abaixo.

**Padrão de eventos:** o estado diz como o mundo *está*; a fila `events` diz o
que *mudou* neste tick (`hit`, `death`, `build`, `alien_windup`...). O cliente e
o HUD consomem, cada um com seu índice. É onde entram som e tremor de tela depois,
sem gambiarra de comparar estado entre frames.

---

## Decisões de design a preservar

- **O combate é ruim de propósito.** Se bater funcionar bem, o jogo vira ação e
  o resto perde sentido. Golpe custa cansaço na escala do sprint; o resultado
  normal é empurrar, não matar. Não "melhore" isso sem perceber o que quebra.
- **Luz é sempre uma troca.** Lanterna e fogueira iluminam e te entregam ao
  alien (`lit_by_structure` entra na percepção dele).
- **O alien sobe escada.** Deixou de ser refúgio garantido — agora é o mesmo
  jogo pra ele: se perceber você em cima, ele vai atrás, entra na escada e
  sobe igual ao jogador (`SimAlien._alien_chase`, via a boca da escada do
  próprio andar — hack de pathing, não navmesh, aceitável porque só existe
  uma escada na casa).
- **Andares têm altura CONTÍNUA** (`height: float`, recalculada tick a tick
  em `WorldState.stair_progress` + `SimNeeds.update_vertical`), não mais
  teleporte discreto. `level` (inteiro) sobrevive só como "andar mais
  próximo", pra filtrar parede/item/luz — nunca mais dispara mudança de
  altura sozinho. Longe da escada os andares continuam a `FLOOR_HEIGHT`
  (2.8) de distância vertical, então visão/ruído/combate entre andares
  continuam bloqueados como antes (`Sim.VERTICAL_REACH` é a tolerância que só
  se abre dentro do vão da escada — é isso que permite lutar no meio dela).
- **Laje do 2º andar desvanece como UM objeto só**, mesmo sendo 4 retângulos
  na simulação (por causa do vão da escada) — `_update_occluders` usa uma
  flag de grupo (`slab_group_occlude`/`slab_group_view`), não uma por
  pedaço, senão apareceria/sumiria em retalhos.
- **2º andar tem piso E paredes, mas ainda NÃO tem telhado nem porta/janela
  própria** (só a escada como acesso). Perímetro simples em `_build_room`
  (`level=1`, sem vão nenhum), mesmo esquema do térreo. `Sim._build_slabs`
  cobre o retângulo inteiro da casa, com o vão da escada (4 retângulos ao
  redor do buraco).
- **Parede do 2º andar some por COMPLETO quando vista de dentro do térreo**
  — não é o desvanecimento normal (`WALL_FADE_*`), é um corte seco
  (`node.visible = false`) em `_update_occluders`, testado antes de
  qualquer cálculo de alpha. O desvanecimento por oclusão é pra parede que
  ocasionalmente atrapalha a câmera; a parede de cima vista de baixo pra
  dentro de casa NUNCA deveria aparecer, então não bastava deixá-la "quase
  invisível" pelo mesmo mecanismo — precisa ser binário. Fora de casa ou já
  no 2º andar, ela volta a aparecer e a desvanecer normal, como qualquer
  parede. `HOUSE_HALF_X/Z` (duplicado do perímetro de `Sim._build_room`)
  decide "dentro de casa"; `p.height <= 0.05` decide "no térreo".
- **Paredes desvanecem agrupadas por LADO** (norte/sul/leste/oeste —
  `_wall_side`, geometria, não é dado de simulação), igual à laje: térreo +
  2º andar do mesmo lado formam uma unidade só. Olhar por trás da casa
  revela o lado de trás inteiro (os dois andares) de uma vez, não peça por
  peça. A regra de "só o occlusor mais próximo desvanece" (evita revelar o
  interior atravessando duas paredes) ainda vale entre PEÇAS individuais —
  só o que desvanece de verdade é o lado inteiro da peça vencedora.
- **Telhado voltou** (`_build_roof`/`Sim.FLOOR_HEIGHT + WALL_HEIGHT` pra
  cima), mas SEM teste de oclusão próprio — no fim de `_update_occluders`
  ele só reflete o que as paredes já decidiram: some por completo dentro do
  perímetro da casa (`HOUSE_HALF_X/Z`), e do lado de fora acompanha o mais
  forte entre `wall_occlude`/`wall_view` (se QUALQUER lado de parede está
  desvanecendo, o telhado inteiro desvanece junto — é uma unidade só com as
  paredes, não um occlusor independente).
- **Janela = muro baixo (sempre sólido, pulável) + folha alternável por
  cima.** O muro baixo garante que fechar a janela nunca vira "andar por
  cima livremente"; a folha (`Sim.Opening`, kind="window") só soma o
  bloqueio de cima quando fechada. `line_blocked` ignora `wall.low`
  (adicionado junto) — senão o parapeito cegaria a visão pra sempre, com a
  janela aberta ou não. Térreo tem 3 janelas (norte, oeste, leste) + a porta
  (sul); 2º andar tem as 4 (norte/oeste/leste/sul, sem porta — lá em cima só
  se entra pela escada). Todas nascem FECHADAS.
- **Cair é possível — só pulando por uma janela ABERTA do 2º andar.**
  `blocked_for_player` deixa passar da beirada da laje se estiver no ar
  (`airborne`); fora isso `on_slab()` bloqueia sempre, ninguém sai da
  beirada sozinho. Uma vez fora, `SimNeeds.step_fall` assume a altura
  (gravidade acelerando, `Sim.FALL_GRAVITY`) até tocar o chão, aplica dano
  proporcional ao que passar de `Sim.FALL_SAFE_HEIGHT` (a mesma tolerância
  do pulo normal) e seta `damage_source = "queda"`. Só o jogador cai — o
  alien nem pula, nunca sai da laje. `FALL_GRAVITY` é exagerado de propósito
  (bem acima do g real) — gravidade fisicamente correta parecia devagar
  demais jogado.
- **Queda machucada derruba (`p.knocked_down`), só levanta ANDANDO.**
  Mesmo padrão do `sitting`: `Sim.MoveCommand` limpa a flag assim que você
  manda mover, igual já fazia pra levantar de sentado — nenhum outro
  comando levanta (golpe/guarda/pulo/interagir ficam bloqueados enquanto
  caído, sentar também). Visual reaproveita a MESMA pose da morte
  (`rotation.z -84°`, `position.y 0.30`) só que recuperável — não é
  `p.alive`, é uma pose a mais no cliente.
- **Subsolo/porão (`level = -1`): escada própria, descida contínua.**
  Segunda escada (`Sim.BASEMENT_STAIR_*`), num canto livre do térreo, longe
  da escada de subida — mesma física dela (`WorldState._rail_blocked_in`
  generalizada pras duas: corrimão nos dois lados, só entra/sai pelas
  pontas). Desce em vez de subir: `SimNeeds.update_vertical` testa
  `basement_stair_progress()` e usa altura NEGATIVA (`-bt * FLOOR_HEIGHT`).
  Por enquanto é só um cômodo pequeno e vazio (`Sim._build_basement`), sem
  porta nem janela — a escada é a única entrada. O alien não desce lá:
  nenhuma rota de patrulha cruza a escada do subsolo, de propósito — é um
  esconderijo.
  - **O chão da cena (Ground, PlaneMesh de uma peça só) não tem vão nenhum.**
    Sem um, olhar escada abaixo bateria num chão sólido — a câmera sempre
    fica ACIMA de y=0 (`cam_target` em `_process`), então o raio até
    qualquer coisa abaixo do nível 0 cruza y=0 no meio do caminho.
    `game_client._build_ground()` esconde o Ground original e reconstrói a
    MESMA área em 4 retângulos ao redor de um vão exatamente no lugar da
    escada do subsolo — o mesmo truque que `Sim._build_slabs` já usa pra
    laje do 2º andar. Sem cor própria (nasce sem `albedo_color`, só o
    cinza/branco padrão do motor): a ideia é reproduzir o Ground original,
    não trocar a aparência do mundo.
  - **Corte binário nas DUAS direções, não só na do 2º andar.** Paredes do
    subsolo só aparecem se você MESMO estiver lá embaixo
    (`game_client._player_underground`) — mesma regra do 2º andar visto de
    baixo, só invertida. Mas o inverso também precisa de corte: uma vez
    embaixo, TUDO que existe acima (chão exterior/`_ground_patch`, mata/
    `_forest_root`, aliens/`_aliens_root`, telhado, `_level_root(0)` inteiro
    — paredes, as duas escadas, itens, porta/janelas do térreo —, e
    `_level_root(1)`) precisa sumir de vez
    (`game_client._update_underground_visibility`). Sem isso a câmera
    continua vendo o chão/casa acima, sólidos, em vez do porão — mesmo com
    o vão da escada resolvido, o resto do exterior ainda tampava tudo.
    Mais cômodos no futuro só precisam repetir o padrão (parede com
    `level` negativo + as mesmas duas regras de corte), sem mecânica nova.
  - **Piso do porão é só VISUAL** (`game_client._build_basement_floor`) —
    `on_slab()` já trata `level <= 0` como "sempre tem chão" (nota no
    método), então o subsolo não precisa de `Slab` na simulação, só de uma
    caixa branca/cinza (sem `albedo_color`, igual ao Ground) sentada em
    `_level_root(-1)`. `Sim.BASEMENT_X/Z/W/D` (perímetro do cômodo) existem
    só pra isso: o cliente desenhar o piso do MESMO tamanho das paredes sem
    duplicar os números soltos de `_build_basement()`.
  - **A escada do subsolo tem raiz PRÓPRIA, fora de `_level_root(0)`.**
    Diferente da escada de subida (que pode sumir junto com o térreo sem
    problema), esta precisa continuar visível mesmo com o corte binário do
    térreo ativo (jogador já embaixo) — é por ela que se sobe de volta.
    `game_client._basement_stairs_root` nunca é escondida por
    `_update_underground_visibility`.
  - **Degraus da escada de descida são FATIAS, não pilares acumulados.**
    `_build_stairs()` (subida) desenha cada degrau como um pilar cheio do
    térreo (y=0) até o próprio topo — funciona lá porque o pilar cheio do
    último degrau fica dentro do vão, no 2º andar. Espelhar isso na descida
    faria o ÚLTIMO degrau (o mais fundo) virar um bloco sólido do chão ao
    teto bem no meio do cômodo pequeno do subsolo — foi um bug real, visto
    em captura de tela. `_build_basement_stairs()` desenha cada degrau como
    só a fatia entre o próprio topo e o próprio fundo (contíguas: o fundo
    de uma é o topo da próxima), fechando a visão por baixo sem esse bloco.
- **Child safety / tom:** o jogo é de terror adulto, mas mantenha a violência no
  registro de tensão e sobrevivência, não gráfica gratuita.

---

## Estado atual e próximos passos

A **fatia vertical está fechada**: cria personagem, sobrevive, luta, constrói,
morre de verdade. O conselho permanente é **jogar ~10 runs antes de adicionar
mais** — a única métrica que importa é "quis tentar de novo depois de morrer?".

Roadmap sugerido, por retorno sobre esforço:
1. **Save/load** — `WorldState` é dado puro, quase de graça, e transforma o jogo.
2. **Som** — a fila de eventos já está pronta; maior retorno em atmosfera.
3. **Mundo maior/vila** — exige carregar por regiões (`walls` como array único
   não escala).

Dívida técnica de quebrar `sim.gd` **paga**: o comportamento de tick foi
extraído para `sim_needs.gd` / `sim_combat.gd` / `sim_alien.gd` (todas
dependem de `Sim`, nunca o contrário). `sim.gd` ficou só com dados, Commands
e criação do mundo — é a API pública que o resto do projeto usa via `Sim.X`.

Marco grande, depois de estabilizar o solo: **coop com servidor dedicado** — a
arquitetura já permite, mas multiplayer multiplica o custo de toda mudança.

---

## Método de trabalho

Edições costumam ser feitas por scripts que fazem substituição de blocos, depois
o arquivo é entregue para eu colar no projeto Godot local. Após mudanças grandes,
vale rodar duas verificações: (1) todo `Sim.X` referenciado pelos outros scripts
existe em `sim.gd`; (2) nenhuma inferência `:=` frágil sobre valor de Array/Dict.
Documentar cada sistema no `README.md`.
