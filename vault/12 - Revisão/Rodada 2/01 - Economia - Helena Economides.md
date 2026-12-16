---
tags: [revisao, rodada-2, economia]
status: concluido
---

# Economia - Helena Economides (Rodada 2 - Correção)

## Resumo

Corrigi 9 scripts da minha área com **18 edições** no total (MoneyService 7, BankSystemServer 1, KaliShopService 2, VIP/DINHEIRO2X/RADIO 1 cada, EconomiaGUI 2, OPENLOJA 1, PixClientSystem 3). Cada script alterado foi relido do Studio depois da edição e os snapshots foram re-verificados por checksum (17/17 arquivos em `game-source/` conferem com o `Source` atual - 0 divergências). Nenhum erro novo foi encontrado na releitura. Não rodei playtest: a verificação é em nível de código-fonte; o comportamento em runtime continua **não testado** e está marcado como tal em cada item.

## Findings: correção → verificação → status

| ID | Status | Script | Mudança aplicada | Verificação |
|----|--------|--------|------------------|-------------|
| E-02 | **Parcial** | `ServerScriptService.services.MoneyService` | `AddMoney` agora lê `2xMoney` (nome real, `FindFirstChild` ou `WaitForChild(…, 5)`) em vez de `Money2x`; guarda de tipo/NaN; `RemoveMoney` morto removido; `DataStoreService`/`store` não usados removidos | Relido do Studio; grep confirma que `2xMoney` é o único nome criado pela Economia. O multiplicador continua **sem nenhum consumidor** porque as fontes de dinheiro (códigos, heist) não chamam `AddMoney` - depende de arquivos de outros agentes (ver Adiados) |
| E-03 | **Corrigido** | `ServerScriptService.BankSystemServer` | Deixou de usar `Workspace:WaitForChild("BankBuild")` (que bloqueava para sempre). Agora procura `BankBuild` na raiz do Workspace **e** em `Workspace["LADO DE FORA"]` (2 modelos, 8 caixas), com `setupBank` por modelo e `warn` se nada for encontrado. Nenhum modelo foi movido | Hierarquia confirmada por consulta pura (2 `BankBuild` em `LADO DE FORA`, 0 na raiz); código relido. Runtime não testado (sem playtest) |
| E-04 | **Parcial** | `StarterGui.Loja.Frame.{VIP,DINHEIRO2X,RADIO}...` | Cada botão agora reage a `PromptGamePassPurchaseFinished`: atualiza o estado do botão e avisa o jogador que o benefício é aplicado ao renascer/reentrar. O benefício em si é do servidor (patch em Adiados) | Relido; o evento foi confirmado como disponível no cliente pela documentação atual. A reaplicação server-side não foi corrigida (GamepassesService fora da lista desta rodada) |
| E-10 | **Corrigido** | `MoneyService` | `SendPix` rejeita NaN e ±infinito; `Pix` faz `math.floor` antes das checagens, rejeita NaN/infinito/≤0 e recheca saldo | Relido; `q ~= q` é o teste de NaN usual em Luau |
| E-11 | **Corrigido** | `MoneyService` | `CheckRateLimit` movido para depois de todas as validações (saldo, destino, autoenvio); falha não consome mais o cooldown de 30 s | Relido. A mesma falha em `CodigosService` fica para a Débora |
| E-12 | **Corrigido** | `MoneyService` | Busca prioriza `Name` exato; `DisplayName` só é aceito se houver **exatamente 1** correspondência; com 2+ retorna erro pedindo o nome de usuário | Relido |
| E-13 | **Adiado** | `MoneyService` | Não persistir a transferência na hora de propósito: um `SetAsync` de `PlayerData` no MoneyService criaria um **terceiro escritor** e agravaria o E-06 (lost update), que está sendo corrigido pela Débora. Deve ser resolvido junto com o escritor único/ProfileStore | Justificativa documentada |
| E-18 | **Parcial** | `ServerScriptService.KaliShopService` | Antes de cobrar: exige `Backpack` (personagem vivo); clona arma/StarterGear antes do débito; só então desconta e entrega. Removido `local Players` não usado | Relido. **UI de compra continua inexistente** (`CompraArmaKali` sem disparador) - criar a interface é trabalho de UI (Lúcia) e exige desenho; adiado |
| E-19 | **Corrigido** | `VIP`, `DINHEIRO2X`, `RADIO` (Loja) | `UserOwnsGamePassAsync` e `PromptGamePassPurchase` dentro de `pcall`; o clique é conectado mesmo se a checagem falhar | Relido nos três |
| E-23 | **Corrigido** | `MoneyService` | `RemoveMoney` (sem chamadores, permitia saldo negativo) removido; store de DataStore morta removida; `AddMoney` mantido como API canônica | Grep de `RemoveMoney`/`AddMoney` sem chamadores externos antes da remoção |
| E-24 | **Parcial** | `StarterGui.EconomiaGUI.MainScript` | `Changed` → `GetPropertyChangedSignal("Value")`; guarda contra `workspace.CurrentCamera == nil` na detecção de mobile | Relido. A constante inconsistente em `CodigosService` fica para a Débora |
| - | **Corrigido (extra)** | `StarterGui.Loja.BTN_OPENLOJA.OPENLOJA` | `WaitForChild("Data")` sem timeout podia prender o script para sempre; agora `WaitForChild("Data", 10)` e `OnMobile` opcional | Relido |
| - | **Corrigido (extra)** | `StarterPlayer.StarterPlayerScripts.PixClientSystem` | Validação de NaN/±infinito no campo de valor (FocusLost e envio) e checagem de tipo da resposta do Knit (`sucesso` boolean, `msg` string) antes de exibir | Relido |
| - | **Investigado, sem mudança** | `MoneyService` | Suspeitei que `self.Server` não existisse no Knit, mas o `KnitServer` faz `service.Client.Server = service` - a chamada é válida e foi mantida | Evidência no `KnitServer` (linhas com `service.Client.Server`) |

## Patch de E-01 para a Débora aplicar (não editei `Economia`)

Causa raiz: `createValue` executa `val.Value = defaultValue` sempre que a instância é nova; `Folder` não tem a propriedade `Value` (verificado: `Value is not a valid member of Folder`). Hoje só funciona quando o `ArmarioService` já criou `AutoEquip` antes (corrida entre os dois `GetAsync`). Se a corrida for perdida, `onPlayerAdded` erra, `Dinheiro` fica 0 e o save do leave grava 0 por cima.

**Antes** (`ServerScriptService.Economia`, linhas 29-42):
```lua
	-- Valores que devem existir para o jogador
	local function createValue(className, name, parent, defaultValue)
		local val = parent:FindFirstChild(name) or Instance.new(className)
		val.Name = name
		if not parent:FindFirstChild(name) then
			val.Value = defaultValue
		end
		val.Parent = parent
		return val
	end

	createValue("BoolValue", "VIP", plr, false)
	createValue("BoolValue", "2xMoney", plr, false)
	createValue("BoolValue", "Radio", plr, false)
	createValue("Folder", "AutoEquip", plr)
```

**Depois - opção A (mínima, recomendada)**:
```lua
	-- Valores que devem existir para o jogador
	local function createValue(className, name, parent, defaultValue)
		local val = parent:FindFirstChild(name) or Instance.new(className)
		val.Name = name
		-- Só atribui .Value quando a classe tem essa propriedade (Folder não tem)
		if defaultValue ~= nil and not parent:FindFirstChild(name) then
			val.Value = defaultValue
		end
		val.Parent = parent
		return val
	end

	createValue("BoolValue", "VIP", plr, false)
	createValue("BoolValue", "2xMoney", plr, false)
	createValue("BoolValue", "Radio", plr, false)
	createValue("Folder", "AutoEquip", plr)
```
(Com `defaultValue ~= nil`, os `BoolValue` continuam recebendo `false`: `false ~= nil` é verdadeiro.)

**Depois - opção B (mais explícita)**:
```lua
	createValue("BoolValue", "VIP", plr, false)
	createValue("BoolValue", "2xMoney", plr, false)
	createValue("BoolValue", "Radio", plr, false)
	if not plr:FindFirstChild("AutoEquip") then
		local autoEquip = Instance.new("Folder")
		autoEquip.Name = "AutoEquip"
		autoEquip.Parent = plr
	end
```

**Recomendação extra para a Débora (E-15)**: antes de usar, validar o retorno do `GetAsync`:
```lua
	if dados ~= nil and type(dados) ~= "table" then
		warn("[Economia] PlayerData em formato inesperado para", plr.UserId, "- mantendo 0 sem sobrescrever")
		dados = nil -- e NUNCA salvar por cima no leave
	end
```
Verificar em playtest com `AutoEquip` ausente no join e com `PlayerData` corrompido.

## Patch do lado servidor de E-04 (para o coordenador decidir quem aplica em `GamepassesService`)

`GamepassesService` não estava na lista editável desta rodada. Uma linha resolve a reaplicação do benefício:

```lua
-- em ServerScriptService.services.GamepassesService:KnitStart()
game:GetService("MarketplaceService").PromptGamePassPurchaseFinished:Connect(function(plr, id, wasPurchased)
	if wasPurchased then
		self:CheckAndApplyAttributes(plr)
	end
end)
```

## Adiados com justificativa

- **E-02 (efeito real do 2x)**: falta rotear as fontes de dinheiro por `MoneyService:AddMoney`. As fontes vivem em `ReplicatedStorage.CodigosModule` (Carla) e `ServerScriptService.HeistJoalheriaV2` (agente do heist) - fora dos meus arquivos desta rodada.
- **E-04 (servidor)**: `GamepassesService` não consta na lista permitida; patch acima pronto.
- **E-06, E-07, E-08, E-09, E-11 (códigos), E-15, E-22, E-24 (constante), E-25**: `Economia`/`CodigosService` são da Débora nesta rodada. E-01/E-15 estão nos patches acima.
- **E-13**: exigiria um terceiro escritor de `PlayerData` (pioraria E-06). Fazer junto com o escritor único.
- **E-14 (webhook)**: `radioconfig` não está na lista desta rodada; a URL segue redigida no snapshot como `<segredo>` e deve ser rotacionada pelo dono.
- **E-16, E-17, E-21**: `GamepassesService`/`radioconfig` fora da lista desta rodada.
- **E-18 (UI da Kali)**: criar interface é trabalho de UI (Lúcia) e precisa de desenho aprovado; o servidor já foi endurecido.
- **E-20**: `CodigosModule` é da Carla.

## Verificação final

- 9 scripts editados, 18 edições; todos relidos do Studio após a edição.
- `game-source/`: 17 arquivos conferidos por comprimento em bytes + soma de bytes contra o `Source` atual - **17 OK, 0 divergências**.
- Erros novos encontrados na releitura: **nenhum**.
- Playtest: **não executado** (proibido nesta rodada) - comportamento em runtime não comprovado.

## Correção pós-playtest: `WaitForChild("Kali")` infinito (E-26)

**Erro confirmado em playtest:** `Infinite yield possible on 'Workspace:WaitForChild("Kali")'` em `StarterPlayer.StarterPlayerScripts.HeistClientSystem` (linha 273).

**Causa raiz (confirmada por consulta pura à hierarquia):** `Workspace.Kali` como filho direto = **0 instâncias**; `Workspace["LADO DE FORA"].Kali` = **1**. O `WaitForChild` sem timeout em caminho inexistente trava a thread para sempre. O mesmo erro existia no servidor: `ServerScriptService.HeistJoalheriaV2` linha 8 `Workspace:WaitForChild("Joalheria")` (Joalheria também só existe dentro de `LADO DE FORA`) e linha 50 `Workspace:WaitForChild("Kali")` - como a linha 8 vem antes de tudo, **o script inteiro do heist no servidor nunca iniciava** (prompts e handlers depois dela jamais eram conectados).

**Mudança aplicada (código apenas, nenhum modelo movido):**
- Helper `esperarModelo(nome, timeout)` nos dois scripts: procura na raiz do Workspace, depois em `LADO DE FORA`, em loop de até 10 s (0,5 s por passo), devolvendo `nil` se não achar.
- `HeistClientSystem`: `kaliModel` pode ser `nil`; o handler de prompt já checava, e o `task.spawn` agora sai cedo (`if not kaliModel then return end`). O resto do heist continua funcionando sem a Kali.
- `HeistJoalheriaV2`: guardas em `botaoMain`/`porta1`/`porta2`/`porta2Forcefield`/`sirene` e nos 3 laços sobre `joalheria` (`joalheria and joalheria:GetChildren() or {}`); avisos quando os modelos não existem.

**Verificação:** `loadstring(Source)` compilou os dois scripts sem erro de sintaxe; trechos alterados relidos do Studio; snapshots conferidos por checksum. **Sem playtest nesta rodada** - em runtime, ainda não comprovado.

**Status:** Corrigido em código (cliente e servidor alinhados).

> Nota de concorrência: `HeistJoalheriaV2` está sendo editado em paralelo pelo agente dono do heist. Durante esta correção, dois guardas meus nos laços de `joalheria` chegaram a ser revertidos por uma escrita concorrente e foram reaplicados. O snapshot é um retrato verificado no momento do checksum (14892 bytes / soma 1259979); se o dono editar de novo, o snapshot dele é que fica válido.

## Nova passada: `WaitForChild` sem timeout / caminhos inexistentes

| Script | Ocorrência | Caminho existe? | Classificação |
|---|---|---|---|
| `HeistClientSystem` | `Workspace:WaitForChild("Kali")` | ❌ (está em `LADO DE FORA`) | **Corrigido (E-26)** |
| `HeistJoalheriaV2` | `Workspace:WaitForChild("Joalheria")`, `Workspace:WaitForChild("Kali")` | ❌ (ambos em `LADO DE FORA`) | **Corrigido (E-26)** |
| `EconomiaGUI.MainScript` | `WaitForChild("Economia")`, `WaitForChild("Dinheiro")`, `ResgataCode`, `CodeResult` | ✅ (criados pelo servidor; resolvem quando `Economia`/`CodigosService` carregam) | Aceito: não são caminhos errados; travam só se o servidor nunca criar (coberto por E-01/E-07) |
| `MoneyService` | `WaitForChild("Economia")` em `AddMoney` | ✅ (existe após a carga) | Aceito: API interna sem chamadores; `2xMoney` já usa timeout de 5 s |
| `GamepassesService` | `LoadingFinished`, `VIP/2xMoney/Radio` (com timeout de 5 s) | ✅ | Aceito |
| `radioconfig` | `Eventos.RadioAction`, `Eventos.ID`, `Character.Radio`, `TextSafety` | ✅ | Aceito |
| `OPENLOJA`, `DragScript`, `BTN_FECHA`, `PixClientSystem` | `Frame`, `PlayerGui`, `Data` (timeout 10 s), `Knit` | ✅ | Aceito |
| `CodigosService`, `Launch`, `CodigosModule` | `TextSafety`, `CodigosModule`, `Knit` | ✅ | Aceito |

## Snapshots atualizados nesta correção

- Novos: `game-source/StarterPlayer/StarterPlayerScripts/HeistClientSystem.lua` (10330 bytes, soma 861884) e `game-source/ServerScriptService/HeistJoalheriaV2.lua` (14892 bytes, soma 1259979).
- Os 11 arquivos alterados por mim nesta sessão foram conferidos contra o `Source` atual: **11 OK, 0 divergências**.

## Links

[[Home]] · [[Equipe de Revisão]] · [[01 - Economia - Helena Economides]] · [[Economia]] · [[Loja e Gamepasses]] · [[Códigos e Recompensas]] · [[PIX]] · [[DataStores]] · [[Salvamento e Carregamento]]