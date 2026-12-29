-- MovementController.client.luau
-- Location: StarterPlayerScripts.Client.Controllers

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Modules = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Modules")
local StateMachine = require(Modules:WaitForChild("StateMachine"))

local player = Players.LocalPlayer

local PLANE_Z = 0
local DASH_SPEED = 70
local HEAVY_HOLD = 0.3
local MAX_AIR_JUMPS = 1 -- 1 = double jump
local AIR_JUMP_SPEED = 60

local LOCKED = {Attack = true, Guard = true, Heal = true, Stunned = true, Eclipse = true}

local KEYS = {
	[Enum.KeyCode.J] = "Attack",
	[Enum.KeyCode.L] = "Dash",
	[Enum.KeyCode.LeftShift] = "Dash",
	[Enum.KeyCode.U] = "Guard",
	[Enum.KeyCode.F] = "Guard",
	[Enum.KeyCode.H] = "Heal",
	[Enum.KeyCode.I] = "Eclipse",
	[Enum.KeyCode.R] = "Eclipse",
}

local humanoid, root, align, antiGravity, sm
local physicsConnection, stateConnection
local facing = 1
local attackToken = 0
local guardHeld = false
local airJumps = 0
local jumpWasDown = false

local function cleanup()
	RunService:UnbindFromRenderStep("SideMovement")
	if physicsConnection then physicsConnection:Disconnect() end
	if stateConnection then stateConnection:Disconnect() end
	physicsConnection, stateConnection, sm = nil, nil, nil
end

local function getAction(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		return "Attack"
	end
	return KEYS[input.KeyCode]
end

-- the first jump is Roblox's default jump; this handles jumps in mid-air only
local function tryAirJump()
	if not sm or humanoid.Health <= 0 then return end
	if humanoid.FloorMaterial ~= Enum.Material.Air then return end
	if airJumps >= MAX_AIR_JUMPS then return end
	if sm.state ~= "Jump" and sm.state ~= "Fall" then return end

	airJumps += 1
	sm:_set("Jump", nil, os.clock())
	local velocity = root.AssemblyLinearVelocity
	root.AssemblyLinearVelocity = Vector3.new(velocity.X, AIR_JUMP_SPEED, 0)
end

local function onInputBegan(input, processed)
	if processed or not sm then return end
	local action = getAction(input)
	if not action then return end

	if action == "Guard" then guardHeld = true end
	sm:request(action, os.clock())

	if action == "Attack" then
		attackToken += 1
		local token = attackToken
		task.delay(HEAVY_HOLD, function()
			if token == attackToken and sm then
				sm:request("Heavy", os.clock())
			end
		end)
	end
end

local function onInputEnded(input)
	local action = getAction(input)
	if action == "Attack" then
		attackToken += 1
	elseif action == "Guard" then
		guardHeld = false
		if sm then sm:releaseGuard(os.clock()) end
	end
end

local function step()
	if not sm or humanoid.Health <= 0 then return end
	local now = os.clock()

	-- keyboard only; does not depend on Roblox's PlayerModule
	local x = 0
	if UserInputService:IsKeyDown(Enum.KeyCode.A) or UserInputService:IsKeyDown(Enum.KeyCode.Left) then
		x -= 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.D) or UserInputService:IsKeyDown(Enum.KeyCode.Right) then
		x += 1
	end
	if UserInputService:GetFocusedTextBox() then x = 0 end -- typing in chat

	sm:setGrounded(humanoid.FloorMaterial ~= Enum.Material.Air)
	sm:setMoving(x ~= 0)

	-- poll Space and react only on the frame it is first pressed
	local jumpDown = UserInputService:IsKeyDown(Enum.KeyCode.Space)
		and not UserInputService:GetFocusedTextBox()
	if jumpDown and not jumpWasDown then
		print("[Jump] state:", sm.state, "floor:", humanoid.FloorMaterial.Name, "used:", airJumps)
		tryAirJump()
	end
	jumpWasDown = jumpDown
	if humanoid.FloorMaterial ~= Enum.Material.Air then airJumps = 0 end
	sm:update(now)
	if guardHeld and sm.state ~= "Guard" then
		sm:request("Guard", now)
	end

	local state = sm.state
	local dashing = state == "Dash" or state == "AirDash"
	if x ~= 0 and not dashing and not LOCKED[state] then
		facing = math.sign(x)
	end

	humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, not (LOCKED[state] or dashing))

	if dashing then
		humanoid:Move(Vector3.new(facing, 0, 0), false)
	elseif LOCKED[state] then
		humanoid:Move(Vector3.zero, false)
	else
		humanoid:Move(Vector3.new(x, 0, 0), false)
	end

	align.CFrame = CFrame.lookAt(Vector3.zero, Vector3.new(facing, 0, 0))
end

local function setupCharacter(character)
	cleanup()
	humanoid = character:WaitForChild("Humanoid")
	root = character:WaitForChild("HumanoidRootPart")
	sm = StateMachine.new()
	facing, attackToken, guardHeld, airJumps = 1, 0, false, 0

	-- keeps the character facing left or right
	humanoid.AutoRotate = false
	local attachment = Instance.new("Attachment")
	attachment.Parent = root
	align = Instance.new("AlignOrientation")
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = attachment
	align.RigidityEnabled = true
	align.CFrame = CFrame.lookAt(Vector3.zero, Vector3.xAxis)
	align.Parent = root

	-- cancels gravity while dashing
	antiGravity = Instance.new("VectorForce")
	antiGravity.Attachment0 = attachment
	antiGravity.RelativeTo = Enum.ActuatorRelativeTo.World
	antiGravity.ApplyAtCenterOfMass = true
	antiGravity.Enabled = false
	antiGravity.Parent = root

	stateConnection = humanoid.StateChanged:Connect(function(_, newState)
		if newState == Enum.HumanoidStateType.Jumping and sm then
			sm:request("Jump", os.clock())
		end
	end)

	-- lock the gameplay plane and apply dash speed
	physicsConnection = RunService.PreSimulation:Connect(function()
		if not sm or not root.Parent then return end
		local velocity = root.AssemblyLinearVelocity
		local dashing = sm.state == "Dash" or sm.state == "AirDash"
		local vx = dashing and facing * DASH_SPEED or velocity.X
		local vy = dashing and 0 or velocity.Y -- dash stays level
		root.AssemblyLinearVelocity = Vector3.new(vx, vy, 0)

		antiGravity.Force = Vector3.new(0, root.AssemblyMass * workspace.Gravity, 0)
		antiGravity.Enabled = dashing

		local offset = root.Position.Z - PLANE_Z
		if math.abs(offset) > 0.05 then
			root.CFrame -= Vector3.new(0, 0, offset)
		end
	end)

	RunService:BindToRenderStep("SideMovement", Enum.RenderPriority.Input.Value + 1, step)
end

UserInputService.InputBegan:Connect(onInputBegan)
UserInputService.InputEnded:Connect(onInputEnded)
player.CharacterAdded:Connect(setupCharacter)
player.CharacterRemoving:Connect(cleanup)

if player.Character then
	setupCharacter(player.Character)
end