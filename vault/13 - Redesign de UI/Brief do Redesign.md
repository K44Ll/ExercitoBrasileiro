# Brief do Redesign de UI

Missão compartilhada da equipe de 5 agentes para reformular TODAS as GUIs do jogo **Exército Brasileiro [EB]** (Roblox Studio, studio_id `f4086611-5482-4136-b54c-4a6a44edff81`).

## Equipe (exatamente 5 agentes)

| # | Nome | Papel | Entregáveis |
|---|------|-------|-------------|
| 1 | **Marcela Viana** | UI/UX Researcher | `01 - Pesquisa e Diretrizes.md`, guia de identidade visual |
| 2 | **Heitor Braga** | UI Architect | `02 - Inventário de GUIs.md`, `03 - Arquitetura do Sistema de UI.md` |
| 3 | **Luna Azevedo** | Visual Designer | `06 - Redesign por GUI.md` (+ implementação no Studio) |
| 4 | **Rafael Sato** | Multiplatform & Accessibility | `05 - Auditoria Multiplataforma.md` (+ implementação) |
| 5 | **Camila Duarte** | QA Engineer & UI Tester | `07 - Relatório de QA.md` |

## Regras da missão

1. **Investigação antes de mudar**: nenhuma GUI é redesenhada antes do inventário (Heitor) e das diretrizes (Marcela) existirem.
2. **Preservar funcionalidades**: nenhuma lógica de negócio pode ser removida por conveniência estética. Integrações entre GUIs e scripts devem continuar funcionando.
3. **Nada de botão decorativo sem função**, nada de elemento interativo sem evento.
4. **PC, mobile e console** devem funcionar; acessibilidade considerada (contraste, legibilidade, foco, não depender só de cor).
5. **Evitar edição simultânea do mesmo arquivo**: cada agente edita apenas o que lhe foi atribuído; conflitos vão para o coordenador.
6. **Evidência sempre**: toda afirmação com caminho `Serviço.GUI.Elemento.Script`, e testes reais (playtest autorizado quando necessário).
7. **Documentação no vault** (`C:\Users\Dell\ExercitoBrasileiro\vault\13 - Redesign de UI\`) e snapshots do código em `game-source/`.
8. Não inventar: distinguir confirmado × inferido × desconhecido.
9. Invoque as skills aplicáveis (brainstorming para trabalho criativo, web-design-guidelines, roblox-ui, roblox-ui-maker, verification-before-completion, etc.).
10. Nunca escrever segredos nos documentos.

## Inventário prévio conhecido (das missões anteriores)

- `StarterGui` tem ~10 ScreenGuis e ~68 LayerCollectors no DataModel inteiro; 19 LocalScripts em StarterGui.
- GUIs principais: Armário, Configurações, Cursor, Economia, KillFeed, Loja, MobileOptimizer, Prancheta, Rádio, Torre, Viagem Rápida, Loading/Menu.
- HUDs do ACS em `ReplicatedStorage.ACS_Engine.HUD` (StatusUI, GunHUD, Crosshair, CombatLog, GPS).
- GUIs dentro de ferramentas: `ServerStorage.Prisão.ToolClient`, `TorreUI`, `ViagemRapidaGUI`.
- Três adaptadores mobile concorrentes: `MobileOptimizer`, `MobileGuiAdapter`, `UIController`.
- Temas: `ReplicatedStorage.UITheme` (usado por 1 script).

## Estado por rodada

- **Rodada 1 (investigação):** Marcela (pesquisa) · Heitor (inventário) · Rafael (auditoria multiplataforma) - somente leitura no Studio.
- **Rodada 2 (sistema de design):** Marcela + Luna definem tokens/identidade; Heitor implementa a arquitetura.
- **Rodada 3 (redesign):** Luna por GUI (com Rafael revisando).
- **Rodada 4 (QA):** Camila valida tudo e reporta.

## Links

[[Equipe de Revisão]] · [[Home]]
