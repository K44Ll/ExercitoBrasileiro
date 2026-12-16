local Players = game:GetService("Players")
local TextService = game:GetService("TextService")

local TextSafety = {}
local lastActions = {}

local function trim(value)
	return value:match("^%s*(.-)%s*$")
end

function TextSafety.ValidateFreeText(value, maxCharacters)
	if type(value) ~= "string" then
		return nil, "invalid_type"
	end

	local normalized = trim(value)
	local ok, length = pcall(utf8.len, normalized)
	if not ok or not length then
		return nil, "invalid_utf8"
	end
	if length == 0 then
		return nil, "empty"
	end
	if length > maxCharacters then
		return nil, "too_long"
	end

	return normalized
end

function TextSafety.ValidateIdentifier(value, maxCharacters, allowedPattern)
	if type(value) ~= "string" then
		return nil, "invalid_type"
	end

	local normalized = trim(value)
	local ok, length = pcall(utf8.len, normalized)
	if not ok or not length then
		return nil, "invalid_utf8"
	end
	if length == 0 or length > maxCharacters then
		return nil, "invalid_length"
	end
	if allowedPattern and not normalized:match(allowedPattern) then
		return nil, "invalid_format"
	end

	return normalized
end

function TextSafety.CheckRateLimit(player, systemKey, cooldownSeconds)
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return false, cooldownSeconds
	end

	local userId = player.UserId
	local now = os.clock()
	local playerActions = lastActions[userId]
	if not playerActions then
		playerActions = {}
		lastActions[userId] = playerActions
	end

	local last = playerActions[systemKey]
	if last and now - last < cooldownSeconds then
		return false, math.ceil(cooldownSeconds - (now - last))
	end

	playerActions[systemKey] = now
	return true, 0
end

function TextSafety.FilterForUser(author, recipient, rawText, maxCharacters)
	local validated, validationError = TextSafety.ValidateFreeText(rawText, maxCharacters)
	if not validated then
		return nil, validationError
	end
	if typeof(author) ~= "Instance" or not author:IsA("Player") then
		return nil, "invalid_author"
	end
	if typeof(recipient) ~= "Instance" or not recipient:IsA("Player") then
		return nil, "invalid_recipient"
	end

	local ok, filtered = pcall(function()
		local result = TextService:FilterStringAsync(validated, author.UserId)
		return result:GetNonChatStringForUserAsync(recipient.UserId)
	end)

	if not ok or type(filtered) ~= "string" or filtered == "" then
		return nil, "filter_failed"
	end

	return filtered
end

function TextSafety.FilterForBroadcast(author, rawText, maxCharacters)
	local validated, validationError = TextSafety.ValidateFreeText(rawText, maxCharacters)
	if not validated then
		return nil, validationError
	end
	if typeof(author) ~= "Instance" or not author:IsA("Player") then
		return nil, "invalid_author"
	end

	local ok, filtered = pcall(function()
		local result = TextService:FilterStringAsync(validated, author.UserId)
		return result:GetNonChatStringForBroadcastAsync()
	end)

	if not ok or type(filtered) ~= "string" or filtered == "" then
		return nil, "filter_failed"
	end

	return filtered
end

Players.PlayerRemoving:Connect(function(player)
	lastActions[player.UserId] = nil
end)

return TextSafety
