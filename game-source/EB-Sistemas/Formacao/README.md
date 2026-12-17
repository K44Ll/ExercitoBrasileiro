# EB-Sistemas / Formacao (staging)

Sistema de formacao militar da Fase 5 da OPERAÇÃO EB EVOLUTION (Equipe 5).
Nada aqui está instalado no jogo: é staging para revisão das Equipes 1, 2, 8, 11 e 12.

- Design: `vault/14 - EB Evolution/12 - Sistema de Formacao.md`
- `src/TrainingSchema.lua`: payload versionado do namespace `training`, store global `EBTraining_v1`, validação e migração de cursos/turmas.
- `src/TrainingService.lua`: catálogo, turmas, inscrição, avaliação por módulo, resultado e certificação (porta `career:Certify` do CareerService).
- `tests/`: suites Lune (harness e fakes próprios, sem dependência do EB-Core).

## Rodar os testes

```powershell
cd game-source/EB-Sistemas/Formacao
C:\Users\Dell\.local\bin\lune.exe run tests\compile_test.luau
C:\Users\Dell\.local\bin\lune.exe run tests\TrainingSchema_test.luau
C:\Users\Dell\.local\bin\lune.exe run tests\TrainingService_test.luau
```

Resultado em 2026-12-17 (Lune 0.11.2): `Compile 2/2`, `Schema 12/12`, `Training 29/29` - 43 verificações, 0 falhas.

## Integração (quando aprovado, fora deste staging)

1. `DataService.RegisterNamespace(TrainingSchema.Namespaces.Training, TrainingSchema.NamespaceSpec())` no boot.
2. `store = data:OpenGlobalStore(TrainingSchema.Namespaces.Store, "TrainingService")`.
3. Permissões `training.*` no catálogo do `Policy` (Equipe 1/2).
4. Eventos `Training.*` definidos no `EventService` (`Config.Events`).
5. `TrainingService.Init({ data, permissions, schema, career, store, audit, events, resolvePlayer })` + `Start()` no Bootstrap.
6. Centro de Operações (Equipe 8) consome `GetCourses`/`OpenClass`/`Enlist`/`FinishClass`; UI pela Equipe 6 via `InterfaceService`.

Não há segredo, credencial ou dado de jogador neste staging.
