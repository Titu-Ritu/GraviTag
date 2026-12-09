--[[
	CosmeticDefinitions
	The single source of truth for every cosmetic. Purely visual: nothing here may
	affect speed, stamina, gravity or tag reach.

	  price   = GraviCoin price (shown in the GraviCoin shop)
	  pass    = key of an EconomyConfig game pass that unlocks it (Robux store)
	  default = owned and equipped by every player from the start
	  unlockLevel = Exclusive rank rewards: owned automatically at this level, never sold
	  animated = titles only: a shine sweeps across the text (TrailFX)
	  style   = trails only: "lightning" draws jagged electric bolts, "galaxy" a starry
	            nebula with weaving strands, "blackhole" a black orb with a glowing
	            ring trailing dark smoke, "twin" two parallel ribbons, "sparkle" a
	            ribbon shedding glints, "snow" a ribbon shedding snowflakes, "cloud" a vapour band leaving puffy clouds, instead
	            of a plain ribbon
	  fx      = gravity / tag effects only: which CosmeticFX look to use, recoloured
	            with this item's colors (defaults to the item's own id)
]]

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local Cosmetics = {}

Cosmetics.Categories = {
	{ id = "Trails", name = "Trails", description = "Ribbons that follow you at speed" },
	{ id = "GravityEffects", name = "Gravity Effects", description = "Bursts when you shift gravity" },
	{ id = "TagEffects", name = "Tag Effects", description = "Plays when you tag someone" },
	{ id = "Emotes", name = "Emotes", description = "Lobby and post-round animations" },
	{ id = "Titles", name = "Titles", description = "Shown above your character" },
}

Cosmetics.RarityOrder = { Common = 1, Rare = 2, Epic = 3, Legendary = 4, Exclusive = 5 }
Cosmetics.RarityColors = {
	Common = rgb(170, 182, 205),
	Rare = rgb(60, 150, 255),
	Epic = rgb(175, 95, 255),
	Legendary = rgb(255, 185, 45),
	Exclusive = rgb(0, 255, 200), -- rank rewards: earned by levelling, never sold
}

-- Title colors per tier (common / rare match their rarity color; epics share a gradient)
local TITLE_COMMON = rgb(170, 182, 205)
local TITLE_RARE = rgb(60, 150, 255)
local TITLE_EPIC, TITLE_EPIC2 = rgb(175, 95, 255), rgb(255, 120, 220)

Cosmetics.Items = {
	-- Every category: 8 Common, 7 Rare, 3 Epic, 2 Legendary.

	-- Trails ---------------------------------------------------------------------------
	{ id = "trail_standard", category = "Trails", name = "Standard Cyan", rarity = "Common", default = true, color = rgb(0, 210, 255), color2 = rgb(0, 120, 255) },
	{ id = "trail_mint", category = "Trails", name = "Mint Breeze", rarity = "Common", price = 150, color = rgb(60, 255, 180), color2 = rgb(180, 255, 230) },
	{ id = "trail_sunset", category = "Trails", name = "Sunset", rarity = "Common", price = 200, color = rgb(255, 140, 60), color2 = rgb(255, 70, 140) },
	{ id = "trail_bubblegum", category = "Trails", name = "Bubblegum", rarity = "Common", price = 200, color = rgb(255, 30, 190), color2 = rgb(255, 100, 220) },
	{ id = "trail_lime", category = "Trails", name = "Lime Zest", rarity = "Common", price = 250, color = rgb(170, 255, 60), color2 = rgb(60, 220, 90) },
	{ id = "trail_electric", category = "Trails", name = "Electric Blue", rarity = "Common", price = 300, color = rgb(40, 140, 255), color2 = rgb(150, 225, 255) },
	{ id = "trail_ocean", category = "Trails", name = "Deep Ocean", rarity = "Common", price = 300, color = rgb(15, 30, 110), color2 = rgb(30, 60, 160) },
	{ id = "trail_ember", category = "Trails", name = "Ember", rarity = "Common", price = 350, color = rgb(255, 90, 30), color2 = rgb(150, 30, 10) },
	{ id = "trail_inferno", category = "Trails", name = "Inferno Red", rarity = "Rare", price = 600, color = rgb(255, 80, 40), color2 = rgb(255, 190, 60) },
	{ id = "trail_ghost", category = "Trails", name = "Ghost White", rarity = "Rare", price = 600, color = rgb(235, 240, 255), color2 = rgb(150, 170, 205) },
	{ id = "trail_toxic", category = "Trails", name = "Toxic", rarity = "Rare", price = 650, color = rgb(150, 255, 40), color2 = rgb(40, 120, 20) },
	{ id = "trail_twinflare", category = "Trails", name = "Twin Flare", rarity = "Rare", price = 700, style = "twin", color = rgb(255, 200, 60), color2 = rgb(255, 80, 40) },
	{ id = "trail_aurora", category = "Trails", name = "Aurora", rarity = "Rare", price = 750, style = "twin", color = rgb(60, 255, 170), color2 = rgb(140, 90, 255) },
	{ id = "trail_stardust", category = "Trails", name = "Stardust", rarity = "Rare", price = 800, style = "sparkle", color = rgb(255, 240, 200), color2 = rgb(255, 190, 90) },
	{ id = "trail_frost", category = "Trails", name = "Frostbite", rarity = "Rare", price = 850, style = "snow", color = rgb(190, 240, 255), color2 = rgb(90, 170, 255) },
	{ id = "trail_lightning", category = "Trails", name = "Lightning", rarity = "Epic", price = 1200, style = "lightning", color = rgb(235, 248, 255), color2 = rgb(40, 140, 255) },
	{ id = "trail_galaxy", category = "Trails", name = "Galaxy", rarity = "Epic", price = 1500, style = "galaxy", color = rgb(80, 110, 255), color2 = rgb(200, 90, 255) },
	{ id = "trail_cyberpulse", category = "Trails", name = "Cyber Pulse", rarity = "Epic", pass = "PremiumEffects", color = rgb(0, 255, 200), color2 = rgb(255, 0, 170) },
	{ id = "trail_blackhole", category = "Trails", name = "Black Hole", rarity = "Legendary", price = 3000, style = "blackhole", color = rgb(25, 12, 45), color2 = rgb(165, 60, 255) },
	{ id = "trail_vip", category = "Trails", name = "VIP Aurum", rarity = "Legendary", pass = "VIP", color = rgb(255, 200, 60), color2 = rgb(0, 210, 255) },

	-- Gravity effects (fx = which CosmeticFX look to use; defaults to the item's own id) --
	{ id = "gfx_standard", category = "GravityEffects", name = "Standard Shift", rarity = "Common", default = true, color = rgb(0, 210, 255), color2 = rgb(140, 120, 255) },
	{ id = "gfx_ripple", category = "GravityEffects", name = "Ripple", rarity = "Common", price = 150, fx = "gfx_rings", color = rgb(0, 200, 255), color2 = rgb(180, 240, 255) },
	{ id = "gfx_sakura", category = "GravityEffects", name = "Sakura", rarity = "Common", price = 200, fx = "petals", color = rgb(255, 170, 210), color2 = rgb(255, 240, 250) },
	{ id = "gfx_sparkburst", category = "GravityEffects", name = "Spark Burst", rarity = "Common", price = 250, fx = "gfx_standard", color = rgb(255, 220, 80), color2 = rgb(255, 140, 40) },
	{ id = "gfx_mintpop", category = "GravityEffects", name = "Mint Pop", rarity = "Common", price = 250, fx = "pop", color = rgb(80, 255, 190), color2 = rgb(200, 255, 240) },
	{ id = "gfx_hexgrid", category = "GravityEffects", name = "Hex Grid", rarity = "Common", price = 300, fx = "hex", color = rgb(0, 255, 200), color2 = rgb(0, 140, 255) },
	{ id = "gfx_pulse", category = "GravityEffects", name = "Pulse", rarity = "Common", price = 300, fx = "gfx_rings", color = rgb(255, 80, 120), color2 = rgb(255, 180, 200) },
	{ id = "gfx_moondust", category = "GravityEffects", name = "Moon Dust", rarity = "Common", price = 350, fx = "gfx_standard", color = rgb(215, 215, 235), color2 = rgb(140, 140, 175) },
	{ id = "gfx_shock", category = "GravityEffects", name = "Electric Shock", rarity = "Rare", price = 400, color = rgb(120, 200, 255), color2 = rgb(255, 255, 255) },
	{ id = "gfx_rings", category = "GravityEffects", name = "Neon Rings", rarity = "Rare", price = 600, color = rgb(0, 255, 170), color2 = rgb(0, 160, 255) },
	{ id = "gfx_spiral", category = "GravityEffects", name = "Spiral Shift", rarity = "Rare", price = 650, fx = "spiral", color = rgb(140, 90, 255), color2 = rgb(0, 220, 255) },
	{ id = "gfx_pillar", category = "GravityEffects", name = "Light Pillar", rarity = "Rare", price = 700, fx = "pillar", color = rgb(255, 240, 180), color2 = rgb(255, 200, 80) },
	{ id = "gfx_plasma", category = "GravityEffects", name = "Plasma Burst", rarity = "Rare", price = 800, color = rgb(255, 90, 200), color2 = rgb(255, 160, 60) },
	{ id = "gfx_toxicburst", category = "GravityEffects", name = "Toxic Burst", rarity = "Rare", price = 800, fx = "gfx_plasma", color = rgb(140, 255, 40), color2 = rgb(40, 160, 20) },
	{ id = "gfx_prism", category = "GravityEffects", name = "Prism", rarity = "Rare", price = 850, fx = "prismshift", color = rgb(255, 90, 200), color2 = rgb(90, 200, 255) },
	{ id = "gfx_frostnova", category = "GravityEffects", name = "Frost Nova", rarity = "Epic", price = 1200, fx = "frostnova", color = rgb(180, 240, 255), color2 = rgb(255, 255, 255) },
	{ id = "gfx_distortion", category = "GravityEffects", name = "Space Distortion", rarity = "Epic", price = 1500, color = rgb(100, 70, 255), color2 = rgb(30, 15, 80) },
	{ id = "gfx_supernova", category = "GravityEffects", name = "Supernova", rarity = "Epic", price = 1800, fx = "supernova", color = rgb(255, 230, 140), color2 = rgb(255, 120, 60) },
	{ id = "gfx_darkmatter", category = "GravityEffects", name = "Dark Matter", rarity = "Legendary", pass = "PremiumEffects", color = rgb(60, 0, 100), color2 = rgb(175, 0, 255) },
	{ id = "gfx_phoenix", category = "GravityEffects", name = "Phoenix Rise", rarity = "Legendary", price = 4000, fx = "phoenix", color = rgb(255, 120, 30), color2 = rgb(255, 220, 80) },

	-- Tag effects ----------------------------------------------------------------------
	{ id = "tag_standard", category = "TagEffects", name = "Standard Tag", rarity = "Common", default = true, color = rgb(255, 80, 40), color2 = rgb(255, 200, 80) },
	{ id = "tag_pop", category = "TagEffects", name = "Pop", rarity = "Common", price = 150, fx = "tag_standard", color = rgb(80, 200, 255), color2 = rgb(200, 240, 255) },
	{ id = "tag_confetti", category = "TagEffects", name = "Confetti", rarity = "Common", price = 200, fx = "confetti", color = rgb(255, 90, 140), color2 = rgb(90, 200, 255) },
	{ id = "tag_starburst", category = "TagEffects", name = "Star Burst", rarity = "Common", price = 250, fx = "tag_standard", color = rgb(255, 220, 60), color2 = rgb(255, 255, 200) },
	{ id = "tag_bubbles", category = "TagEffects", name = "Bubbles", rarity = "Common", price = 250, fx = "bubbles", color = rgb(120, 220, 255), color2 = rgb(220, 250, 255) },
	{ id = "tag_ringtoss", category = "TagEffects", name = "Ring Toss", rarity = "Common", price = 300, fx = "vortex", color = rgb(255, 170, 40), color2 = rgb(255, 230, 120) },
	{ id = "tag_mint", category = "TagEffects", name = "Mint Flash", rarity = "Common", price = 300, fx = "tag_standard", color = rgb(60, 255, 170), color2 = rgb(200, 255, 230) },
	{ id = "tag_smash", category = "TagEffects", name = "Smash", rarity = "Common", price = 350, fx = "tag_explosion", color = rgb(235, 235, 245), color2 = rgb(160, 160, 185) },
	{ id = "tag_lightning", category = "TagEffects", name = "Lightning Strike", rarity = "Rare", price = 500, color = rgb(255, 240, 90), color2 = rgb(120, 200, 255) },
	{ id = "tag_freeze", category = "TagEffects", name = "Freeze", rarity = "Rare", price = 600, fx = "freeze", color = rgb(170, 230, 255), color2 = rgb(255, 255, 255) },
	{ id = "tag_vortex", category = "TagEffects", name = "Vortex", rarity = "Rare", price = 650, fx = "vortex", color = rgb(140, 80, 255), color2 = rgb(0, 220, 255) },
	{ id = "tag_firework", category = "TagEffects", name = "Firework", rarity = "Rare", price = 700, fx = "firework", color = rgb(255, 200, 60), color2 = rgb(255, 60, 60) },
	{ id = "tag_toxic", category = "TagEffects", name = "Toxic Splash", rarity = "Rare", price = 750, fx = "bubbles", color = rgb(140, 255, 40), color2 = rgb(40, 160, 20) },
	{ id = "tag_thunderclap", category = "TagEffects", name = "Thunderclap", rarity = "Rare", price = 850, fx = "thunderclap", color = rgb(200, 120, 255), color2 = rgb(255, 255, 255) },
	{ id = "tag_prism", category = "TagEffects", name = "Prism Shatter", rarity = "Rare", price = 900, fx = "prism", color = rgb(255, 120, 220), color2 = rgb(120, 220, 255) },
	{ id = "tag_glitch", category = "TagEffects", name = "Digital Glitch", rarity = "Epic", price = 800, color = rgb(0, 255, 140), color2 = rgb(255, 0, 120) },
	{ id = "tag_explosion", category = "TagEffects", name = "Energy Explosion", rarity = "Epic", pass = "CustomTagEffects", color = rgb(255, 140, 0), color2 = rgb(255, 240, 180) },
	{ id = "tag_meteor", category = "TagEffects", name = "Meteor Strike", rarity = "Epic", price = 1800, fx = "meteor", color = rgb(255, 120, 40), color2 = rgb(255, 220, 120) },
	{ id = "tag_shadow", category = "TagEffects", name = "Shadow Burst", rarity = "Legendary", pass = "CustomTagEffects", color = rgb(40, 25, 70), color2 = rgb(130, 60, 210) },
	{ id = "tag_judgment", category = "TagEffects", name = "Celestial Judgment", rarity = "Legendary", price = 4500, fx = "judgment", color = rgb(255, 195, 60), color2 = rgb(120, 200, 255) },

	-- Emotes (animations live in Shared.EmoteAnimations, keyed by id) -------------------
	{ id = "emote_wave", category = "Emotes", name = "Wave", rarity = "Common", default = true, color = rgb(200, 212, 235), color2 = rgb(120, 135, 170) },
	{ id = "emote_clap", category = "Emotes", name = "Clap", rarity = "Common", price = 150, color = rgb(255, 210, 120), color2 = rgb(255, 160, 80) },
	{ id = "emote_cheer", category = "Emotes", name = "Cheer", rarity = "Common", price = 200, color = rgb(255, 120, 160), color2 = rgb(255, 210, 90) },
	{ id = "emote_point", category = "Emotes", name = "Point", rarity = "Common", price = 200, color = rgb(120, 220, 255), color2 = rgb(60, 140, 255) },
	{ id = "emote_shrug", category = "Emotes", name = "Shrug", rarity = "Common", price = 250, color = rgb(190, 190, 215), color2 = rgb(120, 120, 150) },
	{ id = "emote_bow", category = "Emotes", name = "Bow", rarity = "Common", price = 300, color = rgb(160, 255, 200), color2 = rgb(60, 200, 140) },
	{ id = "emote_dab", category = "Emotes", name = "Dab", rarity = "Common", price = 350, color = rgb(255, 150, 60), color2 = rgb(255, 80, 120) },
	{ id = "emote_spin", category = "Emotes", name = "Victory Spin", rarity = "Common", price = 400, color = rgb(0, 210, 255), color2 = rgb(200, 240, 255) },
	{ id = "emote_robot", category = "Emotes", name = "Robot", rarity = "Rare", price = 600, color = rgb(150, 200, 255), color2 = rgb(80, 120, 200) },
	{ id = "emote_guitar", category = "Emotes", name = "Air Guitar", rarity = "Rare", price = 650, color = rgb(255, 80, 80), color2 = rgb(255, 180, 60) },
	{ id = "emote_jacks", category = "Emotes", name = "Jumping Jacks", rarity = "Rare", price = 700, color = rgb(120, 255, 120), color2 = rgb(0, 200, 160) },
	{ id = "emote_pushup", category = "Emotes", name = "Push-Ups", rarity = "Rare", price = 750, color = rgb(255, 160, 100), color2 = rgb(200, 80, 60) },
	{ id = "emote_sit", category = "Emotes", name = "Chill Sit", rarity = "Rare", price = 800, color = rgb(140, 180, 255), color2 = rgb(90, 110, 220) },
	{ id = "emote_moonwalk", category = "Emotes", name = "Moonwalk", rarity = "Rare", price = 850, color = rgb(230, 230, 255), color2 = rgb(150, 120, 255) },
	{ id = "emote_flip", category = "Emotes", name = "Gravity Flip", rarity = "Rare", price = 900, color = rgb(60, 150, 255), color2 = rgb(0, 255, 200) },
	{ id = "emote_float", category = "Emotes", name = "Zero-G Float", rarity = "Epic", price = 1500, color = rgb(175, 95, 255), color2 = rgb(0, 210, 255) },
	{ id = "emote_meditate", category = "Emotes", name = "Levitate", rarity = "Epic", price = 1700, color = rgb(255, 230, 150), color2 = rgb(200, 140, 255) },
	{ id = "emote_cartwheel", category = "Emotes", name = "Cartwheel", rarity = "Epic", price = 1900, color = rgb(255, 120, 200), color2 = rgb(120, 200, 255) },
	{ id = "emote_salute", category = "Emotes", name = "VIP Salute", rarity = "Legendary", pass = "VIP", color = rgb(255, 200, 60), color2 = rgb(255, 120, 40) },
	{ id = "emote_upsidedown", category = "Emotes", name = "Anti-Gravity Spin", rarity = "Legendary", price = 4000, color = rgb(120, 90, 255), color2 = rgb(0, 255, 220) },

	-- Titles: one shared look per tier (the tier's rarity color); legendaries each have
	-- their own gradient. Shown as a color -> color2 gradient above the player.
	{ id = "title_rookie", category = "Titles", name = "Rookie", rarity = "Common", default = true, color = TITLE_COMMON },
	{ id = "title_runner", category = "Titles", name = "Runner", rarity = "Common", price = 150, color = TITLE_COMMON },
	{ id = "title_speedy", category = "Titles", name = "Speedy", rarity = "Common", price = 200, color = TITLE_COMMON },
	{ id = "title_walljumper", category = "Titles", name = "Wall Jumper", rarity = "Common", price = 250, color = TITLE_COMMON },
	{ id = "title_gravityfan", category = "Titles", name = "Gravity Fan", rarity = "Common", price = 250, color = TITLE_COMMON },
	{ id = "title_dodger", category = "Titles", name = "Dodger", rarity = "Common", price = 300, color = TITLE_COMMON },
	{ id = "title_sprinter", category = "Titles", name = "Sprinter", rarity = "Common", price = 300, color = TITLE_COMMON },
	{ id = "title_climber", category = "Titles", name = "Climber", rarity = "Common", price = 350, color = TITLE_COMMON },
	{ id = "title_velocity", category = "Titles", name = "Velocity", rarity = "Rare", price = 500, color = TITLE_RARE },
	{ id = "title_hunter", category = "Titles", name = "The Hunter", rarity = "Rare", price = 600, color = TITLE_RARE },
	{ id = "title_ghost", category = "Titles", name = "Ghost", rarity = "Rare", price = 650, color = TITLE_RARE },
	{ id = "title_slippery", category = "Titles", name = "Slippery", rarity = "Rare", price = 700, color = TITLE_RARE },
	{ id = "title_acrobat", category = "Titles", name = "Acrobat", rarity = "Rare", price = 750, color = TITLE_RARE },
	{ id = "title_chaser", category = "Titles", name = "The Chaser", rarity = "Rare", price = 800, color = TITLE_RARE },
	{ id = "title_wallrunner", category = "Titles", name = "Wall Runner", rarity = "Rare", price = 850, color = TITLE_RARE },
	{ id = "title_untouchable", category = "Titles", name = "Untouchable", rarity = "Epic", price = 1000, color = TITLE_EPIC, color2 = TITLE_EPIC2 },
	{ id = "title_orbit", category = "Titles", name = "Orbit Breaker", rarity = "Epic", price = 1800, color = TITLE_EPIC, color2 = TITLE_EPIC2 },
	{ id = "title_master", category = "Titles", name = "Gravity Master", rarity = "Epic", price = 2000, color = TITLE_EPIC, color2 = TITLE_EPIC2 },
	{ id = "title_legend", category = "Titles", name = "Zero-G Legend", rarity = "Legendary", price = 5000, color = rgb(255, 190, 40), color2 = rgb(255, 110, 40) },
	{ id = "title_voidwalker", category = "Titles", name = "Voidwalker", rarity = "Legendary", price = 6000, color = rgb(200, 80, 255), color2 = rgb(90, 200, 255) },

	-- Exclusive rank rewards (ProgressionConfig ranks), on top of each category's 20 --------
	{ id = "title_drifter", category = "Titles", name = "Drifter", rarity = "Exclusive", unlockLevel = 5, color = rgb(120, 220, 255), color2 = rgb(210, 245, 255) },
	{ id = "trail_skywalker", category = "Trails", name = "Skywalker Contrail", rarity = "Exclusive", unlockLevel = 10, style = "cloud", color = rgb(250, 252, 255), color2 = rgb(120, 200, 255) },
	{ id = "gfx_orbital", category = "GravityEffects", name = "Orbital", rarity = "Exclusive", unlockLevel = 20, fx = "orbit", color = rgb(60, 150, 255), color2 = rgb(200, 230, 255) },
	{ id = "tag_gravitywell", category = "TagEffects", name = "Gravity Well", rarity = "Exclusive", unlockLevel = 35, fx = "gravitywell", color = rgb(175, 95, 255), color2 = rgb(255, 150, 240) },
	{ id = "emote_singularity", category = "Emotes", name = "Singularity", rarity = "Exclusive", unlockLevel = 50, color = rgb(255, 120, 220), color2 = rgb(90, 40, 160) },
	{ id = "title_ascended", category = "Titles", name = "Ascended", rarity = "Exclusive", unlockLevel = 75, animated = true, color = rgb(255, 215, 90), color2 = rgb(255, 140, 30) },
	{ id = "trail_gildedstorm", category = "Trails", name = "Gilded Storm", rarity = "Exclusive", unlockLevel = 75, style = "lightning", color = rgb(255, 245, 200), color2 = rgb(255, 170, 30) },
}

Cosmetics.ById = {}
for index, item in Cosmetics.Items do
	item.order = index
	item.color2 = item.color2 or item.color
	Cosmetics.ById[item.id] = item
end

function Cosmetics.itemsInCategory(categoryId: string)
	local list = {}
	for _, item in Cosmetics.Items do
		if item.category == categoryId then
			table.insert(list, item)
		end
	end
	return list
end

return Cosmetics
