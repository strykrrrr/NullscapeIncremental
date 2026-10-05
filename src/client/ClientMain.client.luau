-- Client entry point: starts client controllers.
local Controllers = script.Parent

require(Controllers:WaitForChild("ClientState")).Start()
require(Controllers:WaitForChild("CollectController")).Start()
require(Controllers:WaitForChild("UIController")).Start()
require(Controllers:WaitForChild("MovementController")).Start()
require(Controllers:WaitForChild("AbilityController")).Start()
require(Controllers:WaitForChild("MenuController")).Start()
require(Controllers:WaitForChild("OfferController")).Start()
require(Controllers:WaitForChild("OfflineController")).Start()
require(Controllers:WaitForChild("EventController")).Start()
require(Controllers:WaitForChild("TutorialController")).Start()
