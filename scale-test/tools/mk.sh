# Builds both listening ROMs here, as t.bin and t2.bin, from game.asm of version 60 (in the git history). Needs DASM.
git show acbb533:game.asm > game60.asm
for n in "" 2; do
  python3 build$n.py game60.asm > /dev/null
  ${DASM:-dasm} scaletest$n.asm -f3 -ot$n.bin -lt$n.lst -st$n.sym -I../../vcs -DRATE=1 | grep -i "error\|left\|unkn\|compl"
done
