--!strict
--[[
	DailyRewardController.luau
	Client-side daily reward popup and promo code UI for Galactic Defenders.

	Creates and manages:
	- Daily reward popup with 7-day calendar grid (auto-shown on login if claimable)
	- Claim button that fires ClaimDailyReward to server
	- Promo code entry section with instant success/failure feedback
	- German UI text per project convention

	Calendar visually distinguishes:
	- Past days (claimed in this cycle): dimmed, green border, checkmark
	- Current day (claimable): bright gold glow, pulsing, larger
	- Future days: dimmed, gray border, preview rewards

	Remote connections: DailyRewardStatus, DailyRewardResult, RedeemCodeResult.
	Outgoing remotes: ClaimDailyReward, RedeemCode.

	Follows Loader lifecycle: OnInit (sync setup) then OnStart (async startup).

	Requirements: PLYR-05, PLYR-06
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Packages.Net)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local DailyRewardController = {}

local LocalPlayer = Players.LocalPlayer

----------------------------------------------------------------------
-- Constants
----------------------------------------------------------------------

local NEON_GOLD = Color3.fromRGB(255, 200, 0)
local NEON_CYAN = Color3.fromRGB(0, 220, 255)
local NEON_MAGENTA = Color3.fromRGB(255, 0, 170)
local PANEL_BG = Color3.fromRGB(10, 10, 25)
local TEXT_WHITE = Color3.fromRGB(255, 255, 255)
local TEXT_DIM = Color3.fromRGB(140, 135, 150)
local GREEN_SUCCESS = Color3.fromRGB(30, 200, 80)
local RED_ERROR = Color3.fromRGB(220, 50, 50)
local GRAY_BORDER = Color3.fromRGB(80, 70, 100)
local GREEN_BORDER = Color3.fromRGB(30, 180, 80)
local GOLD_BORDER = Color3.fromRGB(255, 200, 0)
local JACKPOT_MAGENTA = Color3.fromRGB(255, 0, 170)
local BUTTON_CYAN = Color3.fromRGB(0, 180, 220)
local BUTTON_DISABLED = Color3.fromRGB(60, 55, 70)

local DISPLAY_ORDER = 95 -- Above HUD (15), below Game Over

----------------------------------------------------------------------
-- UI element references
----------------------------------------------------------------------

DailyRewardController._screenGui = nil :: ScreenGui?
DailyRewardController._mainPanel = nil :: Frame?
DailyRewardController._calendarFrame = nil :: Frame?
DailyRewardController._dayBoxes = {} :: { Frame }
DailyRewardController._claimButton = nil :: TextButton?
DailyRewardController._claimLabel = nil :: TextLabel?
DailyRewardController._promoInput = nil :: TextBox?
DailyRewardController._redeemButton = nil :: TextButton?
DailyRewardController._promoFeedback = nil :: TextLabel?
DailyRewardController._rewardFeedback = nil :: TextLabel?

----------------------------------------------------------------------
-- State
----------------------------------------------------------------------

DailyRewardController._canClaim = false :: boolean
DailyRewardController._currentDay = 0 :: number -- last completed day in cycle (0-7)
DailyRewardController._nextDay = 1 :: number -- next day to claim (1-7)
DailyRewardController._isOpen = false :: boolean
DailyRewardController._pulseConn = nil :: any

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

--[[
	OnInit: Synchronous initialization.
	Builds the daily reward popup UI (hidden by default).
]]
function DailyRewardController:OnInit()
	self._canClaim = false
	self._currentDay = 0
	self._nextDay = 1
	self._isOpen = false
	self._dayBoxes = {}

	self:_createScreenGui()
	self:_createMainPanel()
	self:_createCalendarGrid()
	self:_createClaimButton()
	self:_createDivider()
	self:_createPromoCodeSection()
	self:_createCloseButton()
end

--[[
	OnStart: Async startup after all controllers initialized.
	Connects to server remotes for daily reward and promo code flow.
]]
function DailyRewardController:OnStart()
	-- DailyRewardStatus: fired on join with canClaim, currentDay, nextDay
	local statusRemote = Net:RemoteEvent("DailyRewardStatus")
	statusRemote.OnClientEvent:Connect(function(data: any)
		if not data then return end

		self._canClaim = data.canClaim or false
		self._currentDay = data.currentDay or 0
		self._nextDay = data.nextDay or 1

		-- Update calendar visuals
		self:_updateCalendar()

		-- Auto-show popup on login if claimable (per user decision: daily reward appears on login)
		if self._canClaim then
			self:_show()
		end
	end)

	-- DailyRewardResult: server response after claim attempt
	local resultRemote = Net:RemoteEvent("DailyRewardResult")
	resultRemote.OnClientEvent:Connect(function(data: any)
		if not data then return end

		if data.success then
			-- Update state
			self._canClaim = false
			self._currentDay = data.day or self._nextDay
			self._nextDay = (self._currentDay % GameConfig.DAILY_REWARD_CYCLE) + 1

			-- Show reward animation
			local reward = data.reward or {}
			local parts: { string } = {}
			if (reward.dollars or 0) > 0 then
				table.insert(parts, "+$" .. tostring(reward.dollars))
			end
			if (reward.stars or 0) > 0 then
				table.insert(parts, "+" .. tostring(reward.stars) .. " Stars")
			end
			self:_showRewardFeedback(table.concat(parts, " "), GREEN_SUCCESS)

			-- Animate claimed day box (flash green)
			self:_animateClaimedDay(self._currentDay)

			-- Update calendar and disable claim button
			self:_updateCalendar()
			self:_updateClaimButton()

			-- Auto-close after 2 seconds
			task.delay(2, function()
				if self._isOpen then
					self:_hide()
				end
			end)
		else
			-- Already claimed or error
			local reason = data.reason or "Bereits abgeholt!"
			self:_showRewardFeedback(reason, RED_ERROR)
			self:_updateClaimButton()
		end
	end)

	-- RedeemCodeResult: server response after promo code attempt
	local redeemResultRemote = Net:RemoteEvent("RedeemCodeResult")
	redeemResultRemote.OnClientEvent:Connect(function(data: any)
		if not data then return end

		if data.success then
			local reward = data.reward or {}
			local parts: { string } = {}
			if (reward.dollars or 0) > 0 then
				table.insert(parts, "+$" .. tostring(reward.dollars))
			end
			if (reward.stars or 0) > 0 then
				table.insert(parts, "+" .. tostring(reward.stars) .. " Stars")
			end
			self:_showPromoFeedback(table.concat(parts, " "), GREEN_SUCCESS)
		else
			local reason = data.reason or "Fehler"
			-- Map server reasons to German UI text
			local germanReason = reason
			if reason == "Invalid code" then
				germanReason = "Ungueltiger Code"
			elseif reason == "Code has expired" then
				germanReason = "Code abgelaufen"
			elseif reason == "Code already redeemed" then
				germanReason = "Bereits eingeloest"
			end
			self:_showPromoFeedback(germanReason, RED_ERROR)
		end

		-- Re-enable redeem button
		if self._redeemButton then
			self._redeemButton.AutoButtonColor = true
			(self._redeemButton :: TextButton).BackgroundColor3 = NEON_CYAN
		end
	end)
end

----------------------------------------------------------------------
-- UI Creation
----------------------------------------------------------------------

--[[
	_createScreenGui: ScreenGui at DisplayOrder 95, hidden by default.
]]
function DailyRewardController:_createScreenGui()
	local gui = Instance.new("ScreenGui")
	gui.Name = "DailyRewardGui"
	gui.DisplayOrder = DISPLAY_ORDER
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Enabled = false
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui", 10)

	self._screenGui = gui
end

--[[
	_createMainPanel: Center panel 450x540 with dark background, neon gold border.
]]
function DailyRewardController:_createMainPanel()
	local gui = self._screenGui
	if not gui then return end

	-- Dim overlay
	local overlay = Instance.new("Frame")
	overlay.Name = "Overlay"
	overlay.Size = UDim2.new(1, 0, 1, 0)
	overlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	overlay.BackgroundTransparency = 0.5
	overlay.BorderSizePixel = 0
	overlay.ZIndex = 1
	overlay.Parent = gui

	-- Main panel
	local panel = Instance.new("Frame")
	panel.Name = "MainPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.new(0.5, 0, 0.5, 0)
	panel.Size = UDim2.new(0, 450, 0, 540)
	panel.BackgroundColor3 = PANEL_BG
	panel.BorderSizePixel = 0
	panel.ZIndex = 2
	panel.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = panel

	local stroke = Instance.new("UIStroke")
	stroke.Color = NEON_GOLD
	stroke.Thickness = 2
	stroke.Parent = panel

	-- Responsive sizing constraint
	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MaxSize = Vector2.new(450, 540)
	sizeConstraint.MinSize = Vector2.new(320, 420)
	sizeConstraint.Parent = panel

	-- Title: "TAEGLICHE BELOHNUNG"
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.new(0.85, 0, 0, 36)
	title.Position = UDim2.new(0.075, 0, 0, 12)
	title.BackgroundTransparency = 1
	title.Text = "TAEGLICHE BELOHNUNG"
	title.TextColor3 = NEON_GOLD
	title.Font = Enum.Font.Code
	title.TextScaled = true
	title.ZIndex = 3
	title.Parent = panel

	local titleConstraint = Instance.new("UITextSizeConstraint")
	titleConstraint.MaxTextSize = 24
	titleConstraint.Parent = title

	-- Reward feedback label (below title, for claim result animation)
	local rewardFeedback = Instance.new("TextLabel")
	rewardFeedback.Name = "RewardFeedback"
	rewardFeedback.Size = UDim2.new(0.8, 0, 0, 24)
	rewardFeedback.Position = UDim2.new(0.1, 0, 0, 50)
	rewardFeedback.BackgroundTransparency = 1
	rewardFeedback.Text = ""
	rewardFeedback.TextColor3 = GREEN_SUCCESS
	rewardFeedback.Font = Enum.Font.Code
	rewardFeedback.TextScaled = true
	rewardFeedback.ZIndex = 3
	rewardFeedback.Parent = panel

	local rewardFbConstraint = Instance.new("UITextSizeConstraint")
	rewardFbConstraint.MaxTextSize = 18
	rewardFbConstraint.Parent = rewardFeedback

	self._rewardFeedback = rewardFeedback
	self._mainPanel = panel
end

--[[
	_createCalendarGrid: 7-day grid showing reward cycle.
	4+3 layout for mobile friendliness.
]]
function DailyRewardController:_createCalendarGrid()
	local panel = self._mainPanel
	if not panel then return end

	local calendarFrame = Instance.new("Frame")
	calendarFrame.Name = "Calendar"
	calendarFrame.Size = UDim2.new(0.9, 0, 0, 220)
	calendarFrame.Position = UDim2.new(0.05, 0, 0, 80)
	calendarFrame.BackgroundTransparency = 1
	calendarFrame.ZIndex = 3
	calendarFrame.Parent = panel

	self._calendarFrame = calendarFrame

	-- Create 7 day boxes in a 4+3 layout
	local boxWidth = 90
	local boxHeight = 90
	local gap = 10
	local startX = 10

	for day = 1, 7 do
		local row = if day <= 4 then 0 else 1
		local col = if day <= 4 then day - 1 else day - 5

		-- Center row 2 (3 items) under row 1 (4 items)
		local rowOffsetX = if row == 1 then startX + (boxWidth + gap) * 0.5 else startX

		local dayBox = Instance.new("Frame")
		dayBox.Name = "Day" .. tostring(day)
		dayBox.Size = UDim2.new(0, boxWidth, 0, boxHeight)
		dayBox.Position = UDim2.new(0, rowOffsetX + col * (boxWidth + gap), 0, row * (boxHeight + gap))
		dayBox.BackgroundColor3 = Color3.fromRGB(25, 22, 40)
		dayBox.BorderSizePixel = 0
		dayBox.ZIndex = 4
		dayBox.Parent = calendarFrame

		local boxCorner = Instance.new("UICorner")
		boxCorner.CornerRadius = UDim.new(0, 6)
		boxCorner.Parent = dayBox

		local boxStroke = Instance.new("UIStroke")
		boxStroke.Name = "DayStroke"
		boxStroke.Color = GRAY_BORDER
		boxStroke.Thickness = 2
		boxStroke.Parent = dayBox

		-- Day label: "Tag N"
		local dayLabel = Instance.new("TextLabel")
		dayLabel.Name = "DayLabel"
		dayLabel.Size = UDim2.new(1, 0, 0.3, 0)
		dayLabel.Position = UDim2.new(0, 0, 0.02, 0)
		dayLabel.BackgroundTransparency = 1
		dayLabel.Text = "Tag " .. tostring(day)
		dayLabel.TextColor3 = TEXT_WHITE
		dayLabel.Font = Enum.Font.Code
		dayLabel.TextScaled = true
		dayLabel.ZIndex = 5
		dayLabel.Parent = dayBox

		local dayLabelConstraint = Instance.new("UITextSizeConstraint")
		dayLabelConstraint.MaxTextSize = 13
		dayLabelConstraint.Parent = dayLabel

		-- Reward amount label
		local reward = GameConfig.DAILY_REWARDS[day]
		local rewardText = ""
		if reward then
			local parts: { string } = {}
			if reward.dollars > 0 then
				table.insert(parts, "$" .. tostring(reward.dollars))
			end
			if reward.stars > 0 then
				table.insert(parts, tostring(reward.stars) .. " Stars")
			end
			rewardText = table.concat(parts, "\n")
		end

		local rewardLabel = Instance.new("TextLabel")
		rewardLabel.Name = "RewardLabel"
		rewardLabel.Size = UDim2.new(0.9, 0, 0.45, 0)
		rewardLabel.Position = UDim2.new(0.05, 0, 0.32, 0)
		rewardLabel.BackgroundTransparency = 1
		rewardLabel.Text = rewardText
		rewardLabel.TextColor3 = NEON_GOLD
		rewardLabel.Font = Enum.Font.Code
		rewardLabel.TextScaled = true
		rewardLabel.ZIndex = 5
		rewardLabel.Parent = dayBox

		local rewardLabelConstraint = Instance.new("UITextSizeConstraint")
		rewardLabelConstraint.MaxTextSize = 12
		rewardLabelConstraint.Parent = rewardLabel

		-- Day 7 JACKPOT label
		if day == 7 then
			local jackpotLabel = Instance.new("TextLabel")
			jackpotLabel.Name = "JackpotLabel"
			jackpotLabel.Size = UDim2.new(1, 0, 0.2, 0)
			jackpotLabel.Position = UDim2.new(0, 0, 0.78, 0)
			jackpotLabel.BackgroundTransparency = 1
			jackpotLabel.Text = "JACKPOT"
			jackpotLabel.TextColor3 = JACKPOT_MAGENTA
			jackpotLabel.Font = Enum.Font.Code
			jackpotLabel.TextScaled = true
			jackpotLabel.ZIndex = 5
			jackpotLabel.Parent = dayBox

			local jackpotConstraint = Instance.new("UITextSizeConstraint")
			jackpotConstraint.MaxTextSize = 11
			jackpotConstraint.Parent = jackpotLabel
		end

		-- Checkmark overlay (hidden by default, shown for claimed days)
		local checkmark = Instance.new("TextLabel")
		checkmark.Name = "Checkmark"
		checkmark.Size = UDim2.new(0.4, 0, 0.3, 0)
		checkmark.Position = UDim2.new(0.55, 0, 0.65, 0)
		checkmark.BackgroundTransparency = 1
		checkmark.Text = "OK"
		checkmark.TextColor3 = GREEN_SUCCESS
		checkmark.Font = Enum.Font.Code
		checkmark.TextScaled = true
		checkmark.Visible = false
		checkmark.ZIndex = 6
		checkmark.Parent = dayBox

		self._dayBoxes[day] = dayBox
	end
end

--[[
	_createClaimButton: Large claim button below calendar.
]]
function DailyRewardController:_createClaimButton()
	local panel = self._mainPanel
	if not panel then return end

	local btn = Instance.new("TextButton")
	btn.Name = "ClaimButton"
	btn.Size = UDim2.new(0.7, 0, 0, 48)
	btn.Position = UDim2.new(0.15, 0, 0, 310)
	btn.AnchorPoint = Vector2.new(0, 0)
	btn.BackgroundColor3 = BUTTON_CYAN
	btn.Text = "BELOHNUNG ABHOLEN!"
	btn.TextColor3 = TEXT_WHITE
	btn.Font = Enum.Font.Code
	btn.TextScaled = true
	btn.ZIndex = 4
	btn.Parent = panel

	local btnCorner = Instance.new("UICorner")
	btnCorner.CornerRadius = UDim.new(0, 6)
	btnCorner.Parent = btn

	local btnSizeConstraint = Instance.new("UISizeConstraint")
	btnSizeConstraint.MinSize = Vector2.new(200, 44) -- 44px mobile compliance
	btnSizeConstraint.Parent = btn

	local btnTextConstraint = Instance.new("UITextSizeConstraint")
	btnTextConstraint.MaxTextSize = 18
	btnTextConstraint.Parent = btn

	btn.MouseButton1Click:Connect(function()
		if not self._canClaim then return end

		-- Disable button and show loading state
		self._canClaim = false
		btn.BackgroundColor3 = BUTTON_DISABLED
		btn.Text = "..."

		-- Fire ClaimDailyReward remote to server
		local claimRemote = Net:RemoteEvent("ClaimDailyReward")
		claimRemote:FireServer()
	end)

	self._claimButton = btn
end

--[[
	_createDivider: Visual divider between calendar and promo code section.
]]
function DailyRewardController:_createDivider()
	local panel = self._mainPanel
	if not panel then return end

	local divider = Instance.new("Frame")
	divider.Name = "Divider"
	divider.Size = UDim2.new(0.85, 0, 0, 2)
	divider.Position = UDim2.new(0.075, 0, 0, 375)
	divider.BackgroundColor3 = GRAY_BORDER
	divider.BorderSizePixel = 0
	divider.ZIndex = 3
	divider.Parent = panel
end

--[[
	_createPromoCodeSection: TextBox + Redeem button + feedback text.
]]
function DailyRewardController:_createPromoCodeSection()
	local panel = self._mainPanel
	if not panel then return end

	-- Section title
	local sectionTitle = Instance.new("TextLabel")
	sectionTitle.Name = "PromoTitle"
	sectionTitle.Size = UDim2.new(0.85, 0, 0, 22)
	sectionTitle.Position = UDim2.new(0.075, 0, 0, 390)
	sectionTitle.BackgroundTransparency = 1
	sectionTitle.Text = "PROMO CODE"
	sectionTitle.TextColor3 = NEON_CYAN
	sectionTitle.Font = Enum.Font.Code
	sectionTitle.TextScaled = true
	sectionTitle.TextXAlignment = Enum.TextXAlignment.Left
	sectionTitle.ZIndex = 3
	sectionTitle.Parent = panel

	local sectionTitleConstraint = Instance.new("UITextSizeConstraint")
	sectionTitleConstraint.MaxTextSize = 14
	sectionTitleConstraint.Parent = sectionTitle

	-- Input container (horizontal layout: TextBox + Button)
	local inputContainer = Instance.new("Frame")
	inputContainer.Name = "PromoInput"
	inputContainer.Size = UDim2.new(0.85, 0, 0, 44)
	inputContainer.Position = UDim2.new(0.075, 0, 0, 418)
	inputContainer.BackgroundTransparency = 1
	inputContainer.ZIndex = 3
	inputContainer.Parent = panel

	-- TextBox input
	local textBox = Instance.new("TextBox")
	textBox.Name = "CodeInput"
	textBox.Size = UDim2.new(0.65, 0, 1, 0)
	textBox.Position = UDim2.new(0, 0, 0, 0)
	textBox.BackgroundColor3 = Color3.fromRGB(30, 25, 45)
	textBox.PlaceholderText = "Code eingeben..."
	textBox.PlaceholderColor3 = TEXT_DIM
	textBox.Text = ""
	textBox.TextColor3 = TEXT_WHITE
	textBox.Font = Enum.Font.Code
	textBox.TextSize = 16
	textBox.ClearTextOnFocus = false
	textBox.ZIndex = 4
	textBox.Parent = inputContainer

	local textBoxCorner = Instance.new("UICorner")
	textBoxCorner.CornerRadius = UDim.new(0, 6)
	textBoxCorner.Parent = textBox

	local textBoxStroke = Instance.new("UIStroke")
	textBoxStroke.Color = GRAY_BORDER
	textBoxStroke.Thickness = 1
	textBoxStroke.Parent = textBox

	local textBoxPadding = Instance.new("UIPadding")
	textBoxPadding.PaddingLeft = UDim.new(0, 8)
	textBoxPadding.PaddingRight = UDim.new(0, 8)
	textBoxPadding.Parent = textBox

	local textBoxSizeConstraint = Instance.new("UISizeConstraint")
	textBoxSizeConstraint.MinSize = Vector2.new(150, 44) -- Mobile finger typing
	textBoxSizeConstraint.Parent = textBox

	-- Normalize display to uppercase as user types
	textBox:GetPropertyChangedSignal("Text"):Connect(function()
		local upper = string.upper(textBox.Text)
		if textBox.Text ~= upper then
			textBox.Text = upper
		end
	end)

	self._promoInput = textBox

	-- Redeem button
	local redeemBtn = Instance.new("TextButton")
	redeemBtn.Name = "RedeemButton"
	redeemBtn.Size = UDim2.new(0.3, 0, 1, 0)
	redeemBtn.Position = UDim2.new(0.7, 0, 0, 0)
	redeemBtn.BackgroundColor3 = NEON_CYAN
	redeemBtn.Text = "EINLOESEN"
	redeemBtn.TextColor3 = TEXT_WHITE
	redeemBtn.Font = Enum.Font.Code
	redeemBtn.TextScaled = true
	redeemBtn.ZIndex = 4
	redeemBtn.Parent = inputContainer

	local redeemCorner = Instance.new("UICorner")
	redeemCorner.CornerRadius = UDim.new(0, 6)
	redeemCorner.Parent = redeemBtn

	local redeemSizeConstraint = Instance.new("UISizeConstraint")
	redeemSizeConstraint.MinSize = Vector2.new(80, 44)
	redeemSizeConstraint.Parent = redeemBtn

	local redeemTextConstraint = Instance.new("UITextSizeConstraint")
	redeemTextConstraint.MaxTextSize = 14
	redeemTextConstraint.Parent = redeemBtn

	redeemBtn.MouseButton1Click:Connect(function()
		local code = textBox.Text
		if code == "" then return end

		-- Disable button during request
		redeemBtn.BackgroundColor3 = BUTTON_DISABLED
		redeemBtn.AutoButtonColor = false

		-- Fire RedeemCode remote with text
		local redeemRemote = Net:RemoteEvent("RedeemCode")
		redeemRemote:FireServer(code)
	end)

	self._redeemButton = redeemBtn

	-- Promo feedback text (below input)
	local feedback = Instance.new("TextLabel")
	feedback.Name = "PromoFeedback"
	feedback.Size = UDim2.new(0.85, 0, 0, 22)
	feedback.Position = UDim2.new(0.075, 0, 0, 470)
	feedback.BackgroundTransparency = 1
	feedback.Text = ""
	feedback.TextColor3 = GREEN_SUCCESS
	feedback.Font = Enum.Font.Code
	feedback.TextScaled = true
	feedback.TextXAlignment = Enum.TextXAlignment.Left
	feedback.ZIndex = 3
	feedback.Parent = panel

	local feedbackConstraint = Instance.new("UITextSizeConstraint")
	feedbackConstraint.MaxTextSize = 14
	feedbackConstraint.Parent = feedback

	self._promoFeedback = feedback
end

--[[
	_createCloseButton: X button in top-right corner of panel.
]]
function DailyRewardController:_createCloseButton()
	local panel = self._mainPanel
	if not panel then return end

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseButton"
	closeBtn.Size = UDim2.new(0, 36, 0, 36)
	closeBtn.Position = UDim2.new(1, -42, 0, 6)
	closeBtn.BackgroundColor3 = Color3.fromRGB(40, 35, 55)
	closeBtn.Text = "X"
	closeBtn.TextColor3 = TEXT_WHITE
	closeBtn.Font = Enum.Font.Code
	closeBtn.TextSize = 18
	closeBtn.ZIndex = 5
	closeBtn.Parent = panel

	local closeCorner = Instance.new("UICorner")
	closeCorner.CornerRadius = UDim.new(0, 6)
	closeCorner.Parent = closeBtn

	closeBtn.MouseButton1Click:Connect(function()
		self:_hide()
	end)
end

----------------------------------------------------------------------
-- Calendar Update
----------------------------------------------------------------------

--[[
	_updateCalendar: Refresh visual state of all 7 day boxes based on
	current cycle position.

	- Past days (day <= currentDay): dimmed, green border, checkmark visible
	- Current claimable day (nextDay, if canClaim): gold glow, pulsing
	- Future days (day > nextDay): dimmed, gray border
]]
function DailyRewardController:_updateCalendar()
	-- Stop existing pulse animation
	if self._pulseConn then
		self._pulseConn:Disconnect()
		self._pulseConn = nil
	end

	for day = 1, 7 do
		local box = self._dayBoxes[day]
		if not box then continue end

		local stroke = box:FindFirstChild("DayStroke") :: UIStroke?
		local checkmark = box:FindFirstChild("Checkmark") :: TextLabel?
		local dayLabel = box:FindFirstChild("DayLabel") :: TextLabel?
		local rewardLabel = box:FindFirstChild("RewardLabel") :: TextLabel?

		if day <= self._currentDay then
			-- Past days: claimed, dimmed, green border, checkmark
			box.BackgroundColor3 = Color3.fromRGB(20, 25, 20)
			box.BackgroundTransparency = 0.3
			if stroke then stroke.Color = GREEN_BORDER end
			if checkmark then checkmark.Visible = true end
			if dayLabel then dayLabel.TextColor3 = TEXT_DIM end
			if rewardLabel then rewardLabel.TextColor3 = TEXT_DIM end
			-- Reset size to normal
			box.Size = UDim2.new(0, 90, 0, 90)
		elseif day == self._nextDay and self._canClaim then
			-- Current claimable day: bright gold, pulsing, larger
			box.BackgroundColor3 = Color3.fromRGB(40, 35, 15)
			box.BackgroundTransparency = 0
			if stroke then stroke.Color = GOLD_BORDER; stroke.Thickness = 3 end
			if checkmark then checkmark.Visible = false end
			if dayLabel then dayLabel.TextColor3 = NEON_GOLD end
			if rewardLabel then rewardLabel.TextColor3 = NEON_GOLD end

			-- Pulsing animation on current day
			self:_startPulseAnimation(box)
		else
			-- Future days: dimmed, gray border
			box.BackgroundColor3 = Color3.fromRGB(25, 22, 40)
			box.BackgroundTransparency = 0.5
			if stroke then stroke.Color = GRAY_BORDER; stroke.Thickness = 2 end
			if checkmark then checkmark.Visible = false end
			if dayLabel then dayLabel.TextColor3 = TEXT_DIM end
			if rewardLabel then rewardLabel.TextColor3 = Color3.fromRGB(180, 160, 80) end
			-- Reset size to normal
			box.Size = UDim2.new(0, 90, 0, 90)
		end
	end

	-- Update claim button state
	self:_updateClaimButton()
end

--[[
	_startPulseAnimation: Subtle size pulse on the current day box using TweenService.
]]
function DailyRewardController:_startPulseAnimation(box: Frame)
	-- Use a repeating tween for the pulse effect
	local function doPulse()
		if not box or not box.Parent then return end

		local tweenIn = TweenService:Create(box, TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), {
			BackgroundTransparency = 0.15,
		})
		tweenIn:Play()
		tweenIn.Completed:Wait()

		if not box or not box.Parent then return end

		local tweenOut = TweenService:Create(box, TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), {
			BackgroundTransparency = 0,
		})
		tweenOut:Play()
		tweenOut.Completed:Wait()
	end

	-- Run pulse loop in a coroutine (tracked via _pulseConn for cleanup)
	local running = true
	local thread = task.spawn(function()
		while running do
			doPulse()
			if not running then break end
		end
	end)

	-- Create a pseudo-connection for cleanup
	self._pulseConn = {
		Disconnect = function()
			running = false
			task.cancel(thread)
		end,
	}
end

--[[
	_updateClaimButton: Enable/disable claim button based on canClaim state.
]]
function DailyRewardController:_updateClaimButton()
	local btn = self._claimButton
	if not btn then return end

	if self._canClaim then
		btn.BackgroundColor3 = BUTTON_CYAN
		btn.Text = "BELOHNUNG ABHOLEN!"
		btn.AutoButtonColor = true
	else
		btn.BackgroundColor3 = BUTTON_DISABLED
		btn.Text = "Bereits abgeholt!"
		btn.AutoButtonColor = false
	end
end

--[[
	_animateClaimedDay: Flash the claimed day box green briefly.
]]
function DailyRewardController:_animateClaimedDay(day: number)
	local box = self._dayBoxes[day]
	if not box then return end

	-- Flash green
	TweenService:Create(box, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		BackgroundColor3 = GREEN_SUCCESS,
		BackgroundTransparency = 0,
	}):Play()

	-- Then return to claimed state
	task.delay(0.5, function()
		if box and box.Parent then
			TweenService:Create(box, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				BackgroundColor3 = Color3.fromRGB(20, 25, 20),
				BackgroundTransparency = 0.3,
			}):Play()
		end
	end)

	-- Show checkmark
	local checkmark = box:FindFirstChild("Checkmark") :: TextLabel?
	if checkmark then
		checkmark.Visible = true
	end

	-- Update border to green
	local stroke = box:FindFirstChild("DayStroke") :: UIStroke?
	if stroke then
		stroke.Color = GREEN_BORDER
		stroke.Thickness = 2
	end
end

----------------------------------------------------------------------
-- Feedback Helpers
----------------------------------------------------------------------

--[[
	_showRewardFeedback: Show floating feedback text for claim result.
	Auto-clears after 3 seconds.
]]
function DailyRewardController:_showRewardFeedback(text: string, color: Color3)
	local label = self._rewardFeedback
	if not label then return end

	label.Text = text
	label.TextColor3 = color
	label.TextTransparency = 0

	-- Auto-clear after 3 seconds
	task.delay(3, function()
		if label and label.Parent then
			TweenService:Create(label, TweenInfo.new(0.5, Enum.EasingStyle.Linear), {
				TextTransparency = 1,
			}):Play()
			task.delay(0.6, function()
				if label and label.Parent then
					label.Text = ""
					label.TextTransparency = 0
				end
			end)
		end
	end)
end

--[[
	_showPromoFeedback: Show feedback text for promo code result.
	Auto-clears after 3 seconds.
]]
function DailyRewardController:_showPromoFeedback(text: string, color: Color3)
	local label = self._promoFeedback
	if not label then return end

	label.Text = text
	label.TextColor3 = color
	label.TextTransparency = 0

	-- Auto-clear after 3 seconds
	task.delay(3, function()
		if label and label.Parent then
			TweenService:Create(label, TweenInfo.new(0.5, Enum.EasingStyle.Linear), {
				TextTransparency = 1,
			}):Play()
			task.delay(0.6, function()
				if label and label.Parent then
					label.Text = ""
					label.TextTransparency = 0
				end
			end)
		end
	end)
end

----------------------------------------------------------------------
-- Show / Hide
----------------------------------------------------------------------

--[[
	_show: Show the daily reward popup.
]]
function DailyRewardController:_show()
	local gui = self._screenGui
	if not gui then return end

	gui.Enabled = true
	self._isOpen = true

	-- Slide-in animation from above
	local panel = self._mainPanel
	if panel then
		panel.Position = UDim2.new(0.5, 0, -0.5, 0)
		TweenService:Create(panel, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Position = UDim2.new(0.5, 0, 0.5, 0),
		}):Play()
	end
end

--[[
	_hide: Hide the daily reward popup.
]]
function DailyRewardController:_hide()
	local panel = self._mainPanel
	if panel then
		TweenService:Create(panel, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Position = UDim2.new(0.5, 0, -0.5, 0),
		}):Play()

		task.delay(0.35, function()
			if self._screenGui then
				self._screenGui.Enabled = false
			end
		end)
	else
		if self._screenGui then
			self._screenGui.Enabled = false
		end
	end

	self._isOpen = false

	-- Stop pulse animation
	if self._pulseConn then
		self._pulseConn:Disconnect()
		self._pulseConn = nil
	end
end

return DailyRewardController
