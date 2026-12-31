---
name: video
description: Pick an animation style from a visual menu, then make the video with that style's skill.
argument-hint: "[idea]"
disable-model-invocation: true
---

# /video

Idea, if already given: $ARGUMENTS

1. **Show the options.** In one message:
   - Show `~/claude-animation-skills/docs/all-styles.gif` with `SendUserFile` (absolute path, `display: "render"`). If that tool is missing, run `open -a Safari <path>` instead.
   - List every style in the table under "The styles" in `~/claude-animation-skills/README.md` as a numbered list: name, what it makes in a few words, the example idea. Read the table each time, since the repo updates itself.
   - Mark `/stick-figure` and `/zach-3d-films` as "voice-over, longer session". If `~/claude-animation-skills/kit/models` is missing, add that they first need `~/claude-animation-skills/install.sh --voice` (about 1 GB).
2. **Ask** which style they want, and for the idea if none was given. If an idea was given, say which one or two styles fit it best. Then stop and wait for the answer. Ask in plain text: `AskUserQuestion` holds only 4 options.
3. **Make it.** Read `~/claude-animation-skills/skills/<style>/SKILL.md` in full and follow it with their idea. Its "base directory" is that folder. Don't call it with the `Skill` tool: these skills are user-invocable only, so the call fails.
