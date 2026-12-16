-- OBSOLETO (K-15): nenhum script do projeto referencia este módulo.
-- O antigo Wait/Spawn/Delay sobre Heartbeat e BindableEvent:connect é substituído
-- pela task library. Tombstone para falhar de forma explícita se voltar a ser requerido.
error("ACS_Engine.Modules.Thread está obsoleto; use task.wait/task.spawn/task.delay.", 0)
