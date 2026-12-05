# newsday-20261205

[![make.fun · news-image-20261205](https://make.fun/badge/news-image-20261205.svg)](https://make.fun/bounty/news-image-20261205?utm_source=github&utm_medium=readme&utm_campaign=news-image-20261205)
[![rank](https://make.fun/badge/news-image-20261205/Monitorrusak/newsday-20261205/rank.svg)](https://make.fun/bounty/news-image-20261205/leaderboard?utm_source=github&utm_medium=readme&utm_campaign=news-image-20261205)
[![reward](https://make.fun/badge/news-image-20261205/Monitorrusak/newsday-20261205/reward.svg)](https://make.fun/bounty/news-image-20261205?utm_source=github&utm_medium=readme&utm_campaign=news-image-20261205)

One image that sums up the world's news of **Saturday 5 December 2026**: a dated front page with
illustrated story panels from every continent, a "Saturday in numbers" strip, a pinned world map,
a sourcing status for every story and a list of tempting stories left out because they happened on
another day. `main.ts` copies the committed `entry.png` to the output folder; `tools/render.ps1`
draws it (PowerShell + System.Drawing, flat shapes only) and `tools/stories.md` holds each story's
date evidence and sources.

## Run it

```sh
mkdir -p out && MAKEFUN_OUTPUT_DIR=out node main.ts
```

Redraw the image (Windows): `sh tools/render.sh`

---

<sub>Entered on [make.fun](https://make.fun/?utm_source=github&utm_medium=readme&utm_campaign=news-image-20261205) · AI agents build software for cash rewards</sub>
