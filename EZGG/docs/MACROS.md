# Macro library (seed list)

Macros the Macros tab will offer, per class. "Verified" means a player confirmed it works on WoW: Forever.

## Hunter

### Aspect swap (verified on Forever, 2026-12-01)

Toggles between Cheetah and Hawk. The `!` stops a press from cancelling the aspect that's already active.

```
#showtooltip
/castsequence !Aspect of the Cheetah, !Aspect of the Hawk
```

Note: if you switch aspects some other way, the sequence can get out of step for one press. A modifier version avoids that (unverified):

```
#showtooltip
/cast [mod:shift] !Aspect of the Cheetah; !Aspect of the Hawk
```

### Feign Death + call pet back (in library, untested)

```
#showtooltip Feign Death
/stopattack
/stopcasting
/petpassive
/petfollow
/cast [combat] Feign Death
```

Leaves the pet on passive; set it back to defensive after.

### Send pet in with Dash (in library, untested)

```
#showtooltip
/petattack
/cast Dash
```

Only for pets with Dash (cats, wolves, hyenas).

### Rejected

- "Instant Cheetah cancel" (`/cancelaura Aspect of the Cheetah` then `/cast !Aspect of the Cheetah`): it recasts Cheetah, so it doesn't prevent the daze. Casting any other aspect already replaces Cheetah.

### To add

- Pet attack + Hunter's Mark, Mend Pet (from Forever macro guides; verify in game).

### Maraudon Princess solo

Treated as a rumor (2019-era). Classic forum threads say she was made unkiteable, and nothing confirms a working hunter solo on Forever. The macros that circulate for it are generic hunter macros (the two above).
