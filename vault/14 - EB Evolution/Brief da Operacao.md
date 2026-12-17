# OPERAÇÃO EB EVOLUTION - Brief e Quadro de Comando

Coordenação de uma evolução completa do projeto **Exército Brasileiro [EB]** (Roblox Studio, studio_id `f4086611-5482-4136-b54c-4a6a44edff81`) com 28 agentes especializados em 12 equipes. Repositório oficial: [K44Ll/ExercitoBrasileiro](https://github.com/K44Ll/ExercitoBrasileiro).

## Comando

- **Coordenador-Geral:** o agente principal (planeja, delega, resolve conflitos, revisa integrações).
- Regras: sem force push; sem publicar produção; sem credenciais em documentos; uma equipe não sobrescreve a outra; contratos antes de implementações dependentes; nada de "concluído" sem teste.

## Roster oficial (28 agentes)

| Equipe | Agentes | Foco |
|---|---|---|
| 1. Arquitetura e EB Core | **Gabriel Nunes** (lead), Renata Prado, Miguel Farias | EB Core, serviços compartilhados, contratos |
| 2. Segurança e Anti-Exploit | **Carla Bastos** (lead), Igor Mendonça, Bianca Rocha | matriz de ameaças, validação, autorização |
| 3. Data Engineering | **Débora Lima** (lead), Vinícius Teixeira, Laura Pires | persistência, locks, migrações |
| 4. Economia e Monetização | **Helena Economides** (lead), Fernando Lopes | extrato, transações, gamepasses |
| 5. Gameplay e Sistemas Militares | **Sofia Ramalho** (lead), Lucas Andrade, Mariana Castro, Pedro Siqueira | carreira, formação, cerimônias, garagem, agenda |
| 6. Interface, UX e Design System | **Marcela Viana** (lead), Heitor Braga, Luna Azevedo, Rafael Sato | design system, GUIs, multiplataforma |
| 7. Performance | **Otávio Fontes** (lead), Juliana Reis | métricas antes/depois, otimização |
| 8. Centro de Operações | **Thiago Carvalho** | mapa interativo, situação, estatísticas |
| 9. Mundo e Imersão | **Vera Nogueira** (lead), Íris Monteiro | ciclo dia/noite, NPCs, interações |
| 10. Documentação e Vault | **Diogo Martins** | sincronizar vault com código |
| 11. QA e Testes | **Camila Duarte** | suíte automatizada, cenários |
| 12. Code Review e Integração | **Alexandre Gomes** (lead), Patrícia Melo | revisão final de tudo |

## Fases e ordem

- **Fase 0 - Investigação:** ler vault, inspecionar código real, divergências doc×código, dependências, estado do Git, métricas de referência.
- **Fase 1 - Estabilização:** vulnerabilidades, bugs críticos, persistência, economia, credenciais. (Boa parte já foi executada nas missões anteriores; esta operação revalida e fecha o que restou.)
- **Fase 2 - Fundamentação:** EB Core (Identity, Permission, Data, Notification, Audit, Interface, Economy, Event services), permissões unificadas, persistência central, contratos.
- **Fase 3 - Experiência:** redesign das GUIs, design system, mobile, HUD, notificações. (Equipe 6 já em operação desde a missão de UI.)
- **Fase 4 - Otimização:** gargalos, carregamento, Workspace, métricas.
- **Fase 5 - Expansão:** Centro de Operações, carreira militar, formação, cerimônias, agenda, garagem, mundo interativo.
- **Fase 6 - Homologação:** testes integrados, regressão, segurança, visual, performance, vault atualizado.

## Quadro de tarefas (atualizado pelo coordenador)

| Fase | Tarefa | Equipe | Responsável | Status |
|---|---|---|---|---|
| 0 | Brief e quadro de comando | Coord. | Coordenador | ✅ |
| 0 | Baseline documental e estado do Git | 10 | Diogo Martins | ✅ |
| 0 | Baseline de revisão (convenções e riscos) | 12 | Alexandre Gomes | ✅ |
| 0 | Contratos do EB Core | 1 | Gabriel Nunes | 🟡 em andamento |
| 1 | Matriz de ameaças e revalidação de segurança | 2 | Carla Bastos | 🟡 em andamento |
| 3 | Redesign de GUIs (lote 1: 10 GUIs) | 6 | Luna Azevedo | ✅ |
| 3 | Guia de Identidade Visual | 6 | Luna Azevedo | ✅ |
| 3 | Input unificado / gamepad / acessibilidade | 6 | Rafael Sato | 🟡 em andamento |
| 3 | QA baseline das GUIs (41 achados) | 11 | Camila Duarte | ✅ |

Legenda: ✅ concluído · 🟡 em andamento · ⚪ planejado · ⛔ bloqueado

## Contratos entre equipes

- O EB Core (Equipe 1) define as APIs que as demais equipes consomem: permissões, dados, notificação, auditoria, economia e eventos. Nenhuma equipe implementa serviço próprio duplicando essas APIs.
- A Equipe 6 consome `UITheme`/`UIComponents`.
- A Equipe 11 (QA) valida cada integração antes de marcar concluída.
- A Equipe 12 revisa todo trabalho antes da homologação.
- Evidência sempre: caminho do script + teste/medição.

## Links

[[Home]] · [[Estado Final da Revisão]] · [[Brief do Redesign]]
