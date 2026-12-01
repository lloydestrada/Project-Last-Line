local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

--[[
	Walk, shamble and gate-hitting animation for the server-built zombie rigs. Joint
	transforms are set locally every frame, so nothing is replicated and zombies far from the
	camera are skipped.

	Motor6D.Transform is applied in the joint frame: for the R6 shoulder and hip frames a
	rotation about Z swings the limb forward/back, positive for the right side and negative
	for the left side on shoulders; both hips take the same sign for an alternating stride.
]]
local ZombieAnimator = {}

local TAG = "Zombie"
local MAX_DISTANCE = 170

local animated = {}

local function track(model)
	if animated[model] then
		return
	end
	local root = model:WaitForChild("HumanoidRootPart", 5)
	local torso = model:WaitForChild("Torso", 5)
	if not (root and torso) then
		return
	end
	local rightShoulder = torso:WaitForChild("Right Shoulder", 5)
	local leftShoulder = torso:WaitForChild("Left Shoulder", 5)
	local rightHip = torso:WaitForChild("Right Hip", 5)
	local leftHip = torso:WaitForChild("Left Hip", 5)
	if not (rightShoulder and leftShoulder and rightHip and leftHip) then
		return
	end

	animated[model] = {
		Root = root,
		RightShoulder = rightShoulder,
		LeftShoulder = leftShoulder,
		RightHip = rightHip,
		LeftHip = leftHip,
		Phase = math.random() * 10,
	}
end

local function step(dt)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local cameraPosition = camera.CFrame.Position

	for model, data in pairs(animated) do
		if not model.Parent then
			animated[model] = nil
		elseif (data.Root.Position - cameraPosition).Magnitude < MAX_DISTANCE then
			local velocity = data.Root.AssemblyLinearVelocity
			local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
			local attacking = model:GetAttribute("Attacking") == true

			data.Phase += dt * (2.5 + speed * 0.6)
			local stride = math.sin(data.Phase) * 0.75 * math.clamp(speed / 9, 0, 1)

			-- arms stay raised in front of the body; they flail faster while hitting the gate
			local lift = 1.35
			local sway = math.sin(data.Phase * 0.5) * 0.06 + stride * 0.12
			if attacking then
				lift = 1.1
				sway = math.sin(data.Phase * 2.4) * 0.45
			end

			data.RightShoulder.Transform = CFrame.Angles(0, 0, lift + sway)
			data.LeftShoulder.Transform = CFrame.Angles(0, 0, -(lift - sway))
			data.RightHip.Transform = CFrame.Angles(0, 0, stride)
			data.LeftHip.Transform = CFrame.Angles(0, 0, stride)
		end
	end
end

function ZombieAnimator.Initialize()
	for _, model in ipairs(CollectionService:GetTagged(TAG)) do
		task.spawn(track, model)
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(function(model)
		task.spawn(track, model)
	end)
	RunService.RenderStepped:Connect(step)
end

return ZombieAnimator
