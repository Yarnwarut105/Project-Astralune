print("Project Astralune Server Started!")

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")

print("Shared modules loaded:", Shared:GetFullName())