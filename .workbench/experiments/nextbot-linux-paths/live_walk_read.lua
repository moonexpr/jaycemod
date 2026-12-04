-- Reads live_walk.lua's result (NS_SLICE6_WALK) as JSON.
return NS_SLICE6_WALK and util.TableToJSON (NS_SLICE6_WALK) or "not run"
