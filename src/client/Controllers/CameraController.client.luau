-- CameraController (LocalScript): place in StarterPlayer > StarterPlayerScripts
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer

local DISTANCE = 32 -- distance from the gameplay plane (Z axis)
local HEIGHT = 4    -- camera height above the character
local FOV = 45      -- lower FOV gives a flatter 2.5D look
local SMOOTH_X = 12 -- higher follows more tightly
local SMOOTH_Y = 6  -- slower on Y so jumps don't jerk the screen
local PLANE_Z = 0

local focus = nil -- point the camera looks at
local lastRoot = nil

local function update(dt)
	local camera = workspace.CurrentCamera
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not camera or not root then
		return
	end

	local target = Vector3.new(root.Position.X, root.Position.Y + HEIGHT, PLANE_Z)

	-- snap instantly after a respawn or a long teleport
	if root ~= lastRoot or not focus or (target - focus).Magnitude > 50 then
		focus = target
		lastRoot = root
	end

	-- frame-rate independent smoothing
	local ax = 1 - math.exp(-SMOOTH_X * dt)
	local ay = 1 - math.exp(-SMOOTH_Y * dt)
	focus = Vector3.new(
		focus.X + (target.X - focus.X) * ax,
		focus.Y + (target.Y - focus.Y) * ay,
		PLANE_Z
	)

	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = FOV
	camera.CFrame = CFrame.lookAt(focus + Vector3.new(0, 0, DISTANCE), focus)
end

-- clear any old binding before binding again
RunService:UnbindFromRenderStep("SideCamera")
RunService:BindToRenderStep("SideCamera", Enum.RenderPriority.Camera.Value + 1, update)