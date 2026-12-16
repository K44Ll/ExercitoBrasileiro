---
tags: [sistema, backend, api, dados]
status: analisado
---

# API de Patentes (eb-bot)

Backend HTTP que o jogo consulta para saber patente, divisão, subdivisão e curso de cada jogador. O código foi analisado a partir do repositório do bot **KALI**: [K44Ll/eb-bot](https://github.com/K44Ll/eb-bot).

## Identificação
- **Objetivo:** expor dados militares (vindos do Discord + SQLite) para o jogo Roblox e para o fluxo de verificação.
- **Localização:** `src/api/server.js` (servidor Fastify) e `src/api/routes/verify.js` (rotas), porta padrão `3233` (`PORT`).
- **Consumidor no jogo:** `ServerScriptService.LS` — `API_BASE = "http://node62.lunes.host:3233"` (linha 7) e `API_BASE .. "/patente/" .. API_PASSWORD .. "/" .. plr.UserId` (linha 14). A senha está embutida no script do jogo (não reproduzida aqui).

## Endpoints (confirmados no código do bot)

| Método | Rota | Autenticação | Resposta |
|---|---|---|---|
| GET | `/patente/:senha/:robloxid` | senha = `SENHA_API` | `{ return: "<tag de patente>" }` ou `{ return: "0" }` se não encontrado; 403 se senha errada |
| GET | `/discordid/:id` | **nenhuma** | `{ return: "<discord uid>" }` ou `{ return: "0" }` |
| GET | `/div/:senha/:robloxid` | senha | `{ roles: [ids de cargo do Discord] }` (503 se bot offline, 404 se membro não existe) |
| GET | `/div/divisao/:senha/:robloxid` | senha | `{ return: "<divisão>" }` ou `{ return: "0" }` |
| GET | `/subdiv/:senha/:robloxid` | senha | `{ return: "<subdivisão>" }` ou `{ return: "N/A" }` |
| GET | `/curso/:senha/:robloxid` | senha | `{ return: "<cursos>" }` ou `{ return: "N/A" }` |
| GET | `/verify/info/:code` | código | dados da verificação pendente |
| POST | `/verify/confirm/:code/:robloxid` | código + validação via noblox | conclui verificação, atualiza nick/cargos do Discord |

Resposta real observada em playtest para `/patente`: `{"return":"[Cmdt]"}` → o jogo aplicou Time `[OF] Oficiais`, Divisão `[CIE]`, Curso `[ITA]` e Subdivisão `N/A`.

## Taxonomia oficial de strings (`src/api/utils/discordHelpers.js`)

### Patentes (`RANK_MAP`)
`[Rcr]` · `[Sd]` · `[Cb]` · `[3° Sgt]` · `[2° Sgt]` · `[1° Sgt]` · `[ST]` · `[Asp]` · `[2° Ten]` · `[1° Ten]` · `[Cap]` · `[Maj]` · `[Ten-Cel]` · `[Cel]` · `[Gen-Brig]` · `[Gen-Div]` · `[Gen-Ex]` · `[SCmdt]` · `[Cmdt]`
Padrão quando não há cargo reconhecido: `[C]`.

### Divisões
Cargos específicos: `[CIE]`, `[FE]`, `[BAC]`, `[PE]`.
Sem cargo específico (por patente): `[PR]` (praças: Rcr, Sd, Cb) · `[GD]` (graduados: 3° Sgt, 2° Sgt, 1° Sgt, ST) · `[OF]` (demais) · `[C]` (civil/sem patente).

### Subdivisões
`[SGEx]` · `[CIOU]` · `[STM]` · padrão `N/A`.

### Cursos
`[ESA]` · `[ITA]` · `[ERP]` · `[AMAN]` · `[CFAP]` · padrão `N/A` (múltiplos separados por vírgula).

## Observações de segurança
- A API é servida em **HTTP puro** (sem TLS) e a senha viaja no **caminho da URL** (fica registrada em logs/proxies). Ver [[Vulnerabilidades Potenciais]].
- `/discordid/:id` não exige autenticação e revela o ID Discord de qualquer Roblox ID cadastrado.
- A senha da API está embutida no cliente do jogo (`LS`), portanto não é segredo real.

## Estado
**Completo** como contrato documentado; a única rota exercitada ao vivo foi `/patente`. A lógica interna do banco SQLite do bot não foi auditada.

## Links
[[Progressão]] · [[DataStores]] · [[Vulnerabilidades Potenciais]] · [[Confirmações em Runtime]] · [[Administração]]
