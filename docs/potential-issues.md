# Potential issues

Things that are hard to test in game during development, either because they
need a situation that's rare or slow to set up, or because they need a
setting nobody is using right now. Each one is a suspicion, not a confirmed
bug. Check it when the situation comes up, then fix it or remove it from the
list.

## RestedXP

- **Top step anchor after the Step N row change.** The Step N row now sits
  inside each current step rather than 5px above it, so the spacing in the
  top anchor (current steps above the guide name) may look different. It was
  last checked in game before that change (PR #10).
- **Timer bars over the Step N row.** RestedXP shows timer bars (quest
  timers and similar) in its footer row. In the bottom anchor the first Step N
  row now sits in that row, so a running timer may overlap it. To check, start
  a timed quest or anything else that shows a RestedXP timer bar.
