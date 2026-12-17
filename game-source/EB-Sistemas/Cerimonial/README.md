# EB-Sistemas / Cerimonial (staging)

Cerimonial, Garagem e Agenda institucional da Fase 5 da OPERAÇÃO EB EVOLUTION
(Equipe 5). Nada aqui está instalado no jogo: é staging para revisão das
Equipes 1, 2, 6, 8, 11 e 12.

- Design: `vault/14 - EB Evolution/13 - Cerimonial, Garagem e Agenda.md`
- `src/CeremonySchema.lua`: payload do namespace `ceremony`, store global `EBCeremony_v1`, validação/migração de cerimônias e do arquivo histórico.
- `src/CeremonyService.lua`: agendamento, abertura, muster, entrega de medalhas (porta `career:GrantDecoration`), encerramento, cancelamento e consulta.
- `src/GarageSchema.lua`: payload do namespace `garage`, store global `EBGarage_v1`, validação/migração de viaturas e utilizações.
- `src/GarageService.lua`: frota por divisão, armazenamento (vaga/zona), retirada/devolução, devolução à força, cooldown e histórico.
- `src/AgendaSchema.lua`: payload do namespace `agenda` (marcas de leitura), store global `EBAgenda_v1`, validação/migração de entradas e comunicados.
- `src/AgendaService.lua`: calendário institucional, RSVP, boletim de comunicados, audiência e resumo.
- `tests/`: suítes Lune (harness e fakes próprios, sem dependência do EB-Core).

## Rodar os testes

```powershell
cd game-source/EB-Sistemas/Cerimonial
C:\Users\Dell\.local\bin\lune.exe run tests\compile_test.luau
C:\Users\Dell\.local\bin\lune.exe run tests\CeremonySchema_test.luau
C:\Users\Dell\.local\bin\lune.exe run tests\CeremonyService_test.luau
C:\Users\Dell\.local\bin\lune.exe run tests\GarageSchema_test.luau
C:\Users\Dell\.local\bin\lune.exe run tests\GarageService_test.luau
C:\Users\Dell\.local\bin\lune.exe run tests\AgendaSchema_test.luau
C:\Users\Dell\.local\bin\lune.exe run tests\AgendaService_test.luau
```

Resultado em 2026-12-17 (Lune 0.11.2): `Compile 6/6`, `CerSchema 11/11`,
`Ceremony 21/21`, `GarSchema 11/11`, `Garage 19/19`, `AgSchema 12/12`,
`Agenda 16/16` - 96 verificações, 0 falhas.

## Integração (quando aprovado, fora deste staging)

1. `DataService:RegisterNamespace(...)` dos namespaces `ceremony`, `garage` e `agenda` com os respectivos `NamespaceSpec()`.
2. Stores globais: `data:OpenGlobalStore("EBCeremony_v1", "CeremonyService")`, `"EBGarage_v1"` e `"EBAgenda_v1"`.
3. Permissões `ceremony.*`, `garage.*` e `agenda.*` no catálogo do `Policy` (Equipe 1/2) - os catálogos estão no documento de design.
4. Eventos definidos no `EventService` (`Config.Events`).
5. Wiring no `EBCoreBootstrap` com as dependências do design; `CeremonyService` recebe a porta da Carreira (`GrantDecoration`) e `AgendaService` pode receber `NotificationService`.
6. UI (Equipe 6) pelas telas listadas no design; Centro de Operações (Equipe 8) deve consumir a Agenda em vez de manter coleção própria.

Não há segredo, credencial ou dado de jogador neste staging.
