# Build 85 simulator and source review

Source 85307f17604f041d49959d9cc208b11ab86c2de9 on compass-1-6-native. GitHub native run 53073055848 and regression run 53073055847 completed successfully. The full target compilation check is unsigned. The Personal simulator suite passed all 22 cases in 1,017.319 s without failures or skips. This run produced no IPA or hardware measurements.

## Navigation findings

The session continues to own the transcript, drafts and voice. Its event subscriptions now live in a modifier and a separate destination builds conversation controls. The root no longer animates the entire hierarchy on tab changes. Custom photo decryption and image preparation moved to a utility task with cancellation and stale-result guards. The fixture has no custom photo and does not use the outer root animation. Those changes cannot be credited for the measured fixture improvements.

| Selection | Energy ms | Economy ms | Still ms |
| --- | ---: | ---: | ---: |
| First Life | 797 | 825 | 1021 |
| First Friday | 958 | 784 | 869 |
| Return to Life | 220 | 222 | 230 |
| Return to Friday | 699 | 733 | 722 |

These are display timestamps after appearance relative to selection. See navigation85.csv for callback entry, first appearance, CPU and body counts. All three Life returns recorded zero tab and assistant body evaluations, against one or more in Build 84. Their callback wall times were 234, 224 and 239 ms. Nine selections still miss the target. First Life spends 573–837 ms between appearance and display timestamp. For the Friday returns 491–527 ms elapse before appearance, with two assistant evaluations and four access evaluations. The setup block inside Friday's appearance callback recorded zero whole milliseconds in all six cases. The largest mixed wake delay was 907 ms and the longest callback gap was 1.223 s. Comparisons come from individual hosted runs with variable load. These timings do not identify one cause of the old 4.58 s interruption.

## Visual review

The inspected Compact85 and Passage85 simulator captures show four communication buttons within one panel above Today. The dashboard greeting is clear. The top surface repeats a greeting in the initial capture. Content can be seen behind the translucent native tab bar at the bottom. The captures do not establish scroll clearance or keyboard safety at other sizes. Stage85 shows the golden abstract presentation with microphone and reply controls. The intended professional human character, hair, facial rig and motion remain open. No claim of physical acceptance, lip synchronization or professional character approval follows from these captures.

## Reproduction

From development run `python3 -B capture_native.py 85` with an authorized GitHub CLI. This checks the registered revision, workflow and branch before comparing all five extracted captures, the Apple JSON and timing CSV byte for byte. Build 84 and Build 85 were both reproduced this way. Retain the checked-in evidence after the CI logs expire.
