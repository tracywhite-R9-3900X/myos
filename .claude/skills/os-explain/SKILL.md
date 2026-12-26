---
name: os-explain
description: How to explain our OS project to its owner, who does not code. Use when reporting progress on the OS, asking for a decision or a hardware test, or when they ask what something means, why we chose it, or say they are lost.
---

# Explaining the OS

The owner sets direction and tests on real PCs. They do not know Bash, Git, containers or
programming. They like short and blunt, and a joke is fine.

## Reporting

1. Start with what they can now see or do.
2. Then what changed and why, in a few sentences.
3. Then what is broken, untested or a guess.
4. Add one improvement idea when there is a good one. Do not build it unasked.

Explain a term in a few words the first time: "the initramfs (a mini-system that starts the real
one)". Use `glossary.md` in this folder so wording stays the same. Add new terms there.

## Decisions

Ask only what changes how the OS feels, costs or risks. Decide technical details and mention them.
Give a recommendation and what each option means in daily use.

## Asking for a hardware test

- Say which PC, whether anything can be lost, and how to get back.
- Number the steps, one action each, and say what they should see.
- Before anything that erases a disk: ask for a backup and name the exact disk.
- Say what to send back: a photo of the screen is fine.

## Honesty

"Works in a VM" is not "works on your PC". Say which one was tested. If an earlier claim was
wrong, correct it first.
