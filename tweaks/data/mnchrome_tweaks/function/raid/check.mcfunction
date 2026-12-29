execute store result score #now mnch.raid run time query gametime
execute as @a[advancements={mnchrome_tweaks:raid/win=true}] if score #now mnch.raid >= @s mnch.raid run advancement revoke @s only mnchrome_tweaks:raid/win
schedule function mnchrome_tweaks:raid/check 10s replace
