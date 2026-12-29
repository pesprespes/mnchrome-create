# the reward comes from the advancement; it can be earned again after an hour, so raid farms do not flood the economy
execute store result score @s mnch.raid run time query gametime
scoreboard players add @s mnch.raid 72000
tellraw @s {"text":"Village saved! Your reward is in your inventory. The next one is ready in an hour.","color":"green"}
playsound minecraft:ui.toast.challenge_complete player @s
