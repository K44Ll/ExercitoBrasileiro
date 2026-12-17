# EB-Sistemas / Carreira (staging)

Ficha de carreira militar da Fase 5 da OPERAÇÃO EB EVOLUTION (Equipe 5).
Nada aqui está instalado no jogo: é staging para revisão das Equipes 1, 2, 11 e 12.

- Design: `vault/14 - EB Evolution/08 - Carreira Militar.md`
- `src/CareerSchema.lua`: payload versionado do namespace `career`, validação e migração.
- `src/CareerService.lua`: registro/consulta/histórico com permissão, auditoria e eventos.
- `tests/`: suites Lune (harness e fakes próprios, sem dependência do EB-Core).

## Rodar os testes

```powershell
cd game-source/EB-Sistemas/Carreira
C:\Users\Dell\.local\bin\lune.exe run tests\CareerSchema_test.luau
C:\Users\Dell\.local\bin\lune.exe run tests\CareerService_test.luau
C:\Users\Dell\.local\bin\lune.exe run tests\compile_test.luau
```

## Integração (quando aprovado, fora deste staging)

1. `DataService.RegisterNamespace(CareerSchema.Namespaces.Career, CareerSchema.NamespaceSpec())` no boot.
2. Permissões `career.*` no catálogo do `Policy` (Equipe 1/2).
3. Eventos `Career.*` definidos no `EventService` (`Config.Events`).
4. `CareerService.Init({ data, identity, permissions, audit, events, schema, archiveStore })` + `Start()` no Bootstrap.
5. UI pela Equipe 6 via `InterfaceService` (nenhum `LocalScript` abre tela por conta própria).

Não há segredo, credencial ou dado de jogador neste staging.
