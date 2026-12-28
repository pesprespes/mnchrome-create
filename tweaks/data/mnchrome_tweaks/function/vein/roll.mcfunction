scoreboard players set @s mnch.hit 0
$scoreboard players set @s $(score) 1
$execute store result score @s mnch.hit run function mt:treasure/mined/$(name) with storage mt:rates
scoreboard players remove @s mnch.left 1
$execute if score @s mnch.hit matches 0 if score @s mnch.left matches 1.. run function mnchrome_tweaks:vein/roll {score:"$(score)",name:"$(name)"}
