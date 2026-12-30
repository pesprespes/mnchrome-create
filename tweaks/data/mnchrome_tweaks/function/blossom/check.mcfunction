# standing near the pedestal while the sword is still in it
execute at @e[type=minecraft:armor_stand,tag=BlessedBlade] run advancement grant @a[distance=..10,advancements={mnchrome_goals:blossom/find=false}] only mnchrome_goals:blossom/find
schedule function mnchrome_tweaks:blossom/check 1s replace
