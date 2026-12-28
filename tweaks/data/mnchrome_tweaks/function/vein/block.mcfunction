# one treasure roll per mined block; stops at the first treasure, a second one would overwrite it
$scoreboard players operation @s mnch.left = @s $(score)
$function mnchrome_tweaks:vein/roll {score:"$(score)",name:"$(name)"}
# blocks that were not rolled still count towards Mine Treasure's total
scoreboard players operation @s mt.total += @s mnch.left
$scoreboard players set @s $(score) 0
