F := FreeGroup("a", "b", "c");;
a := F.1;;
b := F.2;;
c := F.3;;

words := [
    a^2,
    a^-2,
    (a*b)^2,
    (a*b)^3,
    (a*b)^2*a,
    (a*b*c)^2,
    (a^2*b)^2,
    a*(b*c)^2,
    (c*a)^2*b*c*(b^-1*a^-1)^2*c^-1
];;

Print("TLI_GAP_WORD_FORMAT_V1\n");
for word in words do
    Print(String(word), "\n");
od;
Print("DONE\n");
QUIT_GAP(0);
