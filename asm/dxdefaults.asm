;; U.N. Squadron DX - default controls. Assemble with asar onto the FastROM ROM (disjoint from everything else).
;;
;; Stock defaults (the table the game copies to $7EFFD6.. at its cold-boot option init, $01:A2FD + 6): VULCAN = Y,
;; S.WEAPON = B, CHANGE = X. DX: VULCAN = Y (shot), S.WEAPON = B (special), CHANGE = R (next special weapon), and
;; with LR CHANGE (default ON) L = previous special weapon. Only CHANGE moves. The config words are
;; ($7EFFD7 VULCAN, $7EFFD9 S.WEAPON, $7EFFDB CHANGE): X = $4000, R = $1000, so $7EFFDC is $40 -> $10.
;; Attract / demo is unaffected: the demo feeds the recorded LOGICAL input ($FA) after the pad mapping ($00:E1A7).
lorom
assert read1($01A308) == $00 && read1($01A309) == $40, "dxdefaults: unexpected CHANGE default"
org $01A309
    db $10
