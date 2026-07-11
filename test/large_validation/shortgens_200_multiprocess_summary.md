# Multiprocess 200-presentation short-generator validation

- Worker processes: 4
- Worker result rows: 200
- Expected subgroup classes: 139917
- Tested subgroup classes: 139917
- Pure Julia bidirectional-containment passes: 139917
- Oscar bidirectional-containment passes: 139917
- Pure Julia failures: 0
- Oscar failures: 0
- Conversion failures: 0
- Detailed failure rows: 0
- Summed worker search seconds: 6.184315896000001
- Pure Julia shortening seconds: 4.005530196000016
- Oscar shortening seconds: 380.92746564000186
- Bidirectional containment seconds: 349.5418436309986
- Raw Schreier generators: 1941044
- Pure Julia generators: 1250037
- Oscar generators: 1250031
- Raw Schreier total word length: 10808834
- Pure Julia total word length: 6307402
- Oscar total word length: 6575678

Every shortened subgroup is compared with the original Schreier subgroup by explicit generator-membership checks in both directions. No group family uses an index-only or other special-case test.
