---
tags: [relatório, limitações, auditoria]
status: analisado
---

# Limitações da Investigação

## Identificação
- **Objetivo:** registrar o que esta engenharia reversa **não** conseguiu determinar, por que, e qual o impacto de cada lacuna nas conclusões.
- **Escopo:** vale para a base inteira (59 documentos no momento da auditoria), não para um sistema específico.
- **Regra seguida:** onde não houve verificação, o texto diz **Desconhecido** com a razão; deduções são marcadas como **inferido**.

## 1. Análise estática, sem playtest
- **O que falta:** execução do jogo, MicroProfiler, Script Profiler, FPS, memória em runtime, comportamento de física, temporizações reais, fluxo completo de jogador.
- **Por quê:** o Studio está em modo Edit e a regra da missão proíbe playtest e alterações.
- **Impacto:** tudo que depende de execução é inferido: custo real dos `while` loops, se `Knit.OnStart()` do PIX realmente nunca resolve, se o heist trava no `WaitForChild`, se o anti-cheat fica preso, se a prisão consegue posicionar o preso. As conclusões estáticas desses pontos são fortes (o código mostra o caminho), mas não foram observadas em execução.
- **Mitigação:** as afirmações de comportamento vêm de leitura de código e estão marcadas como confirmadas apenas quando o caminho é determinístico.

## 2. Código de terceiros não auditado
- **O que falta:** análise linha a linha de **96 dos 137 ModuleScripts** (70,1%): 70 pacotes em `ReplicatedStorage.Packages`, 21 módulos do TopbarPlus e 5 do HD Admin.
- **Por quê:** são bibliotecas embarcadas (Knit, Comm, Component, Input, Promise, Signal, Trove, Timer, Streamable, TableUtil, Option, EnumList, HD Admin, TopbarPlus); a missão documenta o jogo, não as bibliotecas.
- **Impacto:** comportamento interno de Knit/Comm (criação de remotes), HD Admin (banimentos, ranks, DataStores) e TopbarPlus (UI) é tratado como caixa-preta. O [[DataStores]] marca o schema do HD Admin como **Desconhecido**.
- **Mitigação:** os pontos de contato usados pelo jogo foram lidos (ex.: `KnitServer`, `AddServices` ignorando scripts, `HD Admin.Core.Loader` → `require(3239236979)`).

## 3. API externa de patentes inacessível
- **O que falta:** não foi possível consultar `http://node62.lunes.host:3233` (base HTTP citada em [[Protocolos]] com senha embutida redigida). O formato real das respostas, a estabilidade do serviço e as strings exatas de patente/divisão vêm de fora do place.
- **Impacto:** a discussão `[Cb]` vs `[Cb] Cabo` depende de o valor canônico vir da API. Há evidência interna forte (o mapeamento `['[Cb]'] = teams['[PR] Praças']` em `ServerScriptService.LS`), mas não a resposta real da API.
- **Mitigação:** todos os pontos que dependem dela foram marcados como inferidos nos documentos de origem.

## 4. Comportamento de DataStore não verificável nesta sessão
- **O que falta:** se o motor converte a chave numérica `plr.UserId` para string (colidindo com `tostring(uid)` gravado pelo `CodigosService`); comportamento de `SetAsync` concorrente; orçamento real de requisições; efeito de falhas de leitura em produção.
- **Por quê:** exigiria executar o jogo com acesso à API de DataStore, o que não é possível em modo Edit somente-leitura.
- **Impacto:** o risco "duas grafias da mesma chave" em `PlayerData` fica como probabilidade, não certeza. Os riscos de ausência de `UpdateAsync`, retry e lock são certos pelo código.

## 5. StreamingEnabled e conteúdo em runtime
- **O que falta:** o place tem `StreamingEnabled = true`; o que o cliente recebe em cada momento do jogo pode diferir do DataModel completo do Edit.
- **Impacto:** contagens de partes/descendentes valem para o Edit; comportamento de GUIs e scripts que dependem de `WaitForChild` pode variar em runtime.
- **Mitigação:** as conclusões sobre scripts usam caminhos declarados, não posição espacial.

## 6. Segredos e serviços externos
- **O que falta:** URLs de webhook, senhas de API e chaves foram **redigidas** por política; não foi verificado se os endpoints respondem, quem os controla ou se já vazaram.
- **Impacto:** as vulnerabilidades de segredo exposto são estruturais (o valor está no código replicado), não dependem do valor exato.

## 7. Vault em escrita durante a auditoria
- **O que falta:** estabilidade do snapshot. O vault mudou durante esta passagem: a primeira varredura listou um `Portas e Interações do Mundo.md` na raiz que não existia na varredura final (restou só o de `02 - Sistemas`), e o total de documentos caiu de 60 para 59 antes dos meus três relatórios.
- **Impacto:** contagens de documentos são um instantâneo de 2026-12-16; links quebrados podem ser corrigidos por outros agentes depois.

## 8. Papéis inferidos por nome
- **O que falta:** 10 scripts do [[Catálogo de Arquivos]] têm papel marcado *inferido* (portas, `Part.Script`/`Union.Script` das bases), sem leitura confirmatória registrada.
- **Impacto:** a função exata de cada um não é afirmada como fato.

## 9. Sem exploração ativa
- **O que falta:** nenhuma vulnerabilidade foi explorada. As gravidades são julgamento estático.
- **Impacto:** impacto real (ex.: se um `ModTable.DamageMod` gigante passa na heurística) não foi medido; pré-requisitos foram lidos no código.

## 10. Versão publicada vs. place aberto
- **O que falta:** o DataModel editado pode conter alterações não publicadas em relação ao jogo no ar.
- **Impacto:** conclusões descrevem o estado atual do lugar no Studio, não necessariamente a versão que os jogadores veem.

## 11. Cobertura de ModuleScripts
- **O que falta:** 96 pacotes de terceiros sem análise individual; dos 12 módulos do jogo, `Shared.Hello` (função trivial) e `FX.config` só aparecem no catálogo.
- **Impacto:** nenhum sistema de gameplay depende de módulo do jogo não referenciado, mas um bug dentro de um pacote de terceiros não seria encontrado por esta base.

## 12. Limites do próprio método de contagem
- Percentuais por contagem de instâncias tratam igualmente scripts de 1 e de 2.846 linhas.
- A contagem de linhas inclui linhas vazias e comentários (46.385 é a métrica bruta, igual à usada em [[Análise Geral]]).

## Estado
Lacunas conhecidas e declaradas. Nenhuma delas invalida o inventário (100% por contagem) nem as conclusões estruturais de segurança; todas limitam o que se pode afirmar sobre runtime, terceiros e a API externa.

## Links
[[Auditoria Completa]] · [[Cobertura da Análise]] · [[Análise Geral]] · [[DataStores]] · [[RemoteFunctions]] · [[Protocolos]] · [[Vulnerabilidades Potenciais]] · [[Home]]
