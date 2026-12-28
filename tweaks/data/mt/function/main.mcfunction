# Mine Treasure 1.4.6 mt:main + vein support (Liteminer breaks many blocks in one tick, the original rolls only once)
execute as @a at @s run function mnchrome_tweaks:vein/all

# execute as every player
execute as @a at @s run function mt:run

# execute as every entity
execute as @e[type=#mt:targets,tag=mt.entity] run function mt:enrun
