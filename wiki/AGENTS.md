# Topics

Topic sources live in `topics/`. [../build/generate-about-topics.ps1](../build/generate-about-topics.ps1) turns them into `about_*.help.txt`.

- A topic answers one question. Do not add material that answers a different one.
- New concept: propose the topic name, parent and keywords, then get human agreement before creating it.
- Splitting, renaming or re-parenting a topic is a human decision.
- Adding a cmdlet: put its `.LINK about_<topic>` in the function help. Index lists are generated from that link; never hand-edit them.
- Every topic header needs `topic:` and `keywords:`; every topic except the root also needs `parent:`.
- Do not edit generated files. `d365bap.tools/en-us/about_*.help.txt` is CI-owned.
