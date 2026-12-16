# Mapa do Projeto

Visão estrutural do jogo **Exército Brasileiro [EB]** no estado atual do DataModel (`Place1`, placeId `121821352024962`, Studio em modo Edit).

> Métricas coletadas diretamente do DataModel via Roblox Studio MCP. Contagens confirmadas; a descrição funcional de cada área está nos documentos linkados.

## Números gerais

| Métrica | Valor |
|---|---|
| Descendentes totais do DataModel | 44.314 |
| Scripts e LocalScripts | 170 |
| ModuleScripts | 137 |
| Total de containers de código Luau | 307 |
| BaseParts no Workspace | 23.745 (apenas 42 não ancoradas) |
| RemoteEvents | 47 |
| RemoteFunctions | 4 |
| UnreliableRemoteEvents | 0 |
| BindableEvents | 4 |
| BindableFunctions | 1 |
| Máximo de jogadores | 60 |
| StreamingEnabled | true |

### Scripts por serviço

| Serviço | Scripts |
|---|---|
| Workspace | 89 |
| ServerScriptService | 26 |
| StarterPlayer | 20 |
| StarterGui | 19 |
| ReplicatedStorage | 13 |
| StarterPack | 2 |
| ServerStorage | 1 |

### Classes mais frequentes

`Part` 22.811 · `BlockMesh` 6.657 · `SpecialMesh` 2.395 · `Weld` 1.496 · `Model` 1.421 · `StatsItem` 1.108 · `Decal` 851 · `MeshPart` 828 · `WeldConstraint` 706 · `StyleRule` 535 · `CylinderMesh` 450 · `Attachment` 404 · `Sound` 341 · `Frame` 288 · `BoolValue` 261 · `TextLabel` 227 · `UICorner` 197 · `Folder` 184 · `UnionOperation` 181 · `ImageLabel` 163 · `ModuleScript` 137 · `Seat` 127 · `TextButton` 112

## Estrutura por serviço

### ServerScriptService (26 scripts)
Núcleo de lógica do servidor. Principais: `ACS_Server` (combate), `PrisaoServer`, `PrivateServerService`, `ArmarioService`, `TorreServer`, `HeistJoalheriaV2`, `AdminService`, `LS`, `RopeDamper`, `CodigosService`, `KaliShopService`, `ViagemRapidaServer`, `portaconfig`, `Economia`, `BankSystemServer`, `Billboard`, `RecrutamentoChatService`, `SoftShutdown`, `KnitServer`, `MainMenuService`, `Gamepasses.Launch`, `Gamepasses.radioconfig`, `CDA Revision AC`, `Script`, serviços em `services/` (`KillLogService`, `SegurarService`).
→ [[Inicialização]] · [[Dependências]]

### ReplicatedStorage (13 scripts)
`ACS_Engine` (engine de armas/HUD do ACS), `Gd.Prancheta`, `Gd.Recrutamento`, `Gd.Segurar`.
→ [[ACS Framework]] · [[Prancheta]] · [[Recrutamento]] · [[Segurar]]

### StarterPlayer (20 scripts)
- `StarterCharacterScripts.ACS_Client.ACS_Framework` (2.845 linhas) e `FX` → [[ACS - Cliente]]
- `StarterPlayerScripts`: `ACS_EventHandler`, `PrivateServerClient`, `UIController`, `PrisaoClient`, `HeistClientSystem`, `PixClientSystem`, `LoadingUI`, `MobileGuiAdapter`, `AdminBarClient`, `AntiCheatClient`, `AudioConfigManager`, `DeathCameraTween`, `UniversalHoverEffect`, `AutoJJSHandler`, `EnviaDevice`, `AbreGUI`, `Client`, `Data.LocalScript`
→ [[Cliente e Servidor]] · [[Fluxos de Interface]]

### StarterGui (19 scripts)
Interfaces: `PranchetaManager`, `Armario-Armario`, `EconomiaGUI`, `ConfiguracoesUI`, `Loja`, `RadioGUI`, `TorreUI`, `ViagemRapidaGUI`, `LoadingUI`, `MobileOptimizer`, `CustomCursorGUI`, `KillFeedGUI`.
→ [[Menus]] · [[HUD]]

### StarterPack / ServerStorage
- `StarterPack`: ferramentas `Continência`, `Descansar`.
- `ServerStorage`: `Prisão.ToolClient`.

### Workspace
Mundo construído: bases do Exército (`Build-EB`, `Base-BAC`, `Base-CIE`, `Base-FE`, `Base-PE`), `BASE-TREINO`, `LADO DE FORA` (208 filhos), pavimentos da Casa Civil (`Pavimento_CasaCivil`, `Pavimento_Saloes`, `Pavimento_Gabinete`), `Mobiliario`, `Iluminacao`, `Circulacao`, `Estrutura`, `Terreo`, `Exterior`, `REC-TAF`, `ACS_WorkSpace`, `Viagem Rapida`, `HD Admin`, `TopbarPlus`, `Refeitório` (NPC Edvaldo), `Scanner`, torres, parkour, `segmento-muro`, portões.
→ [[Mundo]] · [[Portas e Interações do Mundo]]

## Times (Teams)

`[C] Civil` · `[PR] Praças` · `[OF] Oficiais` · `[GD] Graduados` · `[BAC] Comandos` · `[FE] Forças Especiais` · `[CIE] Centro de Inteligência do Exército` · `[PE] Polícia do Exército`

→ [[Progressão]] · [[Regras]]

## Subsistemas externos embarcados

- **ACS** - engine de armas e combate (servidor, cliente, HUD) → [[ACS Framework]]
- **Knit** - framework de serviços no servidor (`KnitServer`) → [[Inicialização]]
- **HD Admin** - administração de terceiros em `Workspace.HD Admin` → [[Administração]]
- **TopbarPlus** - barra superior de ícones (`Workspace.TopbarPlus`) → [[Menus]]

## Links

[[Home]] · [[Visão Geral]] · [[Catálogo de Arquivos]] · [[Glossário]]
