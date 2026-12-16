---
tags: [indice, glossario]
status: analisado
---

# Glossário

Termos do domínio do jogo **Exército Brasileiro [EB]**. A coluna **Fonte** indica se o significado foi confirmado pelo código/hierarquia ou se é uma interpretação (inferida).

## Siglas e facções

| Termo | Significado | Fonte |
|---|---|---|
| **EB** | Exército Brasileiro — nome do jogo e do time principal. | Confirmado (nome do place e das bases) |
| **BAC** | Time/divisão de **Comandos** (`[BAC] Comandos`). O que a sigla expande exatamente não aparece no código. | Confirmado o time; expansão desconhecida |
| **CIE** | **Centro de Inteligência do Exército** (`[CIE] Centro de Inteligência do Exército`). | Confirmado (nome do Team) |
| **FE** | **Forças Especiais** (`[FE] Forças Especiais`). | Confirmado (nome do Team) |
| **PE** | **Polícia do Exército** (`[PE] Polícia do Exército`). | Confirmado (nome do Team) |
| **ACS** | Nome da engine de armas/combate embarcada (`ACS_Engine`, `ACS_Server`, `ACS_Client`, `ACS_Framework`). A expansão da sigla não aparece no código; a versão declarada em `GameRules.Config` é `ACS 2.0.1 - R6`. | Confirmado o uso e a versão; expansão desconhecida |
| **CDA** | Sigla do fork do ACS usado no jogo (`CDA Revision AC`, rodapé "CDA AC REVISION ACS"). Expansão não documentada no código. | Desconhecida |
| **JJS** | Sigla do `AutoJJSHandler` (toca animação em mensagens CAIXA ALTA com `!`). Expansão não documentada. | Desconhecida |
| **TAF** | Provável **Teste de Aptidão Física** (modelos `TAF-REC`, `REC-TAF`). | Inferido |
| **STS-REC / ZONA-REC-NEW** | Estruturas da área de recrutamento no mundo. Significado das siglas desconhecido. | Desconhecido |
| **HD Admin** | Pacote de administração de terceiros embarcado em `Workspace.HD Admin`. | Confirmado |
| **TopbarPlus** | Biblioteca de UI de barra superior embarcada em `Workspace.TopbarPlus`. | Confirmado |
| **Knit** | Framework de serviços do servidor (`ReplicatedStorage.Packages.Knit`). | Confirmado |

## Postos e patentes (`leaderstats.Patente`)

As strings abaixo são usadas pelo `LS` e pelo `PatenteService` (mapas de time). A expansão segue a hierarquia militar brasileira e é **interpretada**:

| Código | Leitura | Time associado |
|---|---|---|
| `[C]` | Civil | `[C] Civil` |
| `[Rcr]` | Recruta | `[PR] Praças` |
| `[Sd]` | Soldado | `[PR] Praças` |
| `[Cb]` | Cabo | `[PR] Praças` |
| `[3° Sgt]`, `[2° Sgt]`, `[1° Sgt]`, `[ST]` | Sargentos e Subtenente | `[GD] Graduados` |
| `[Asp]`, `[2° Ten]`, `[1° Ten]`, `[Cap]`, `[Maj]`, `[Ten-Cel]`, `[Cel]` | Oficiais (aspirante a coronel) | `[OF] Oficiais` |
| `[Gen-Brig]`, `[Gen-Div]`, `[Gen-Ex]` | Generais | `[OF] Oficiais` |
| `[SCmdt]`, `[Cmdt]` | Subcomandante e Comandante | `[OF] Oficiais` |

Times: `[C] Civil`, `[PR] Praças`, `[GD] Graduados`, `[OF] Oficiais`, `[BAC] Comandos`, `[FE] Forças Especiais`, `[CIE] Centro de Inteligência do Exército`, `[PE] Polícia do Exército`.

## Perfil do jogador

| Termo | Significado | Fonte |
|---|---|---|
| **leaderstats** | Pasta replicada do jogador com `Patente`, `Divisão`, `Subdivisão`, `Curso`, `Dispositivo`. | Confirmado (`LS`) |
| **Patente** | String com o código de posto (ex.: `[Cb]`), carregada da API externa. | Confirmado |
| **Divisão** | Divisão do jogador (`[CIE]`, `[BAC]`, `[FE]`, `[PE]`, `[Dev]`, `[Co-Dev]`), também da API. | Confirmado |
| **Subdivisão / Curso** | Campos de perfil adicionais vindos da API (`/subdiv`, `/curso`). | Confirmado |
| **Dispositivo** | Ícone do aparelho do jogador: 📱 mobile, 💻 PC, 🎮 console. | Confirmado (`LS` + `EnviaDevice`) |

## Sistemas e objetos

| Termo | Significado | Fonte |
|---|---|---|
| **Armário** | Sistema de vestiário/auto-equipar nos prédios das bases (`Armario-armario`, `ArmarioService`). | Confirmado |
| **AutoEquip** | Conjunto de itens do armário salvos por jogador (DataStore `AutoEquip_v2`, pasta `plr.AutoEquip`). | Confirmado |
| **Prancheta** | Ferramenta de RP (prancheta) que lista jogadores e notas; só dada a Cabo+ ou não-praça/não-civil. | Confirmado |
| **Recrutamento** | Ferramenta de RP usada para recrutar jogadores no chat (com gate de permissão). | Confirmado |
| **Segurar / Algemar** | Ferramenta/sistema que imobiliza outro jogador (weld `SegurarWeld`, zera WalkSpeed, webhook "Algemou"). | Confirmado |
| **Nocaute / Collapsed** | Atributo `ACS_Client.Collapsed` do ACS quando o jogador está caído; permite ser arrastado (`Drag`) ou algemado. | Confirmado |
| **Surrender** | Atributo `ACS_Client.Surrender` (render-se). | Confirmado |
| **Breach** | Arrombar portas no ACS (cargas de breaching). | Confirmado |
| **Stance** | Postura da arma (ex.: 0/1/2) sincronizada pelo ACS. | Confirmado |
| **FireTeam / Squad** | Esquadrão do jogador com nome e cor (`Alpha`, `Bravo`, `Charlie`, `Delta`). | Confirmado |
| **Heist** | Assalto à Joalheria (remotes `Heist_HackStart`, `Heist_BreakGlass`, `Heist_SellJewels`, ...). | Confirmado |
| **Viagem Rápida** | Teleporte entre pontos do mapa (`Workspace["Viagem Rapida"]`), bloqueado em combate. | Confirmado |
| **Torre / Parkour / Obby** | Desafios de escalada/trilha com botões no mundo e cronômetro no `TorreServer`/`TorreClient`. | Confirmado o sistema; botões físicos são placeholders |
| **Prisão** | Sistema de cadeia (celas, countdown, liberação) com pendências salvas. | Confirmado |
| **Banco** | Área de banco (`BankSystemServer` + modelos no mundo). | Confirmado |
| **PIX** | Transferência de dinheiro entre jogadores com taxa de 10–30% (`MoneyService`). | Confirmado |
| **Gamepass** | Compra Robux: VIP (`1836212393`), 2x Dinheiro (`1836554340`), Rádio (`1840927349`). | Confirmado |
| **VIP / 2xMoney / Radio** | `BoolValue`s no jogador criados pela `Economia` e preenchidos pelo `GamepassesService`. | Confirmado |
| **Money2x** | Nome legado esperado pelo `MoneyService` que não existe (o real é `2xMoney`) — inconsistência. | Confirmado |
| **MasterVolume** | SoundGroup global criado/garantido pelo `AudioConfigManager`. | Inferido a partir do código |
| **LoadingFinished** | RemoteEvent que avisa o servidor que o cliente terminou de carregar. | Confirmado |
| **MainMenuEvent** | RemoteEvent do menu principal (`"Play"` → `LoadCharacter`). | Confirmado |
| **TriggerAutoEquip** | BindableEvent criado pelo `ArmarioService` para reaplicar itens salvos. | Confirmado |
| **RecrutamentoChatGate** | RemoteFunction criada em runtime para validar o chat de recrutamento. | Confirmado |

## Personagens e lugares

| Termo | Significado | Fonte |
|---|---|---|
| **Kali** | NPC/figura do jogo (modelo em `LADO DE FORA.Kali`, animações em `RBX_ANIMSAVES.Kali`, assinatura "[Maj] Kali" nos webhooks), dona da loja de armas. | Confirmado o nome; papel de loja confirmado pelo `KaliShopService` |
| **Edvaldo** | NPC do Refeitório (`Workspace.Refitório.Edvaldo`), com animação própria e script de cabeça. | Confirmado |
| **Build-EB / Base-BAC / Base-CIE / Base-FE / Base-PE** | Conjuntos de construção das bases por time. | Confirmado |
| **Planalto / Casa Civil** | Conjunto arquitetônico do Palácio do Planalto e da Casa Civil (`Spawn_Presidente`, `Pavimento_*`, `Mobiliario`, `Iluminacao`). | Confirmado pela estrutura do Workspace |
| **Spawn_Presidente** | Modelo do gabinete/sala do presidente. | Confirmado |
| **Refeitório** | Área com o NPC Edvaldo. | Confirmado |
| **Scanner** | Modelo com luz e script próprio. | Confirmado |
| **ACS_WorkSpace** | Pasta do Workspace usada pela engine ACS (Client/Server, portas). | Confirmado |

## Links
[[Visão Geral]] · [[Inicialização]] · [[Cliente e Servidor]] · [[Fluxo de Dados]] · [[Dependências]] · [[Catálogo de Arquivos]] · [[Mapa do Projeto]] · [[Home]]
