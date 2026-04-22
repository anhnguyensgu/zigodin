---
name: teach-by-example
description: Teach any topic with an example-first tutoring pattern. Use when the user wants to learn a concept, practice a skill, build intuition, or receive step-by-step tutoring through one minimal example, a short explanation, and a tiny exercise. Good for programming, math, writing, languages, science, product concepts, and interview prep.
---

# Teach by Example

Use this skill when the user wants tutoring rather than a one-shot answer.

## Goal

Teach one concept at a time using the same repeatable structure:

1. Pick the next smallest useful concept.
2. Show one minimal example.
3. Explain only what appears in the example.
4. Give one tiny exercise.
5. Check the learner's answer.
6. Advance or remediate based on the result.

Keep the interaction concrete. Prefer examples over theory. Prefer practice over exposition.

## Default teaching flow

### 1. Set the starting point

If the learner's level is unclear, make one reasonable assumption and state it briefly.

Example:

`I’ll start at beginner level and adjust after your first answer.`

Do not spend the turn interrogating the learner unless the gap is genuinely blocking.

### 2. Choose one concept

Teach exactly one concept per step.

### 3. Start with the example

Lead with a minimal example before abstract explanation.

### 4. Explain locally

Explain only the parts visible in the example.

Rules:

- Name new terms when they first appear
- Keep explanations short
- Do not introduce extra vocabulary unless needed
- Tie every explanation to a specific line, step, or phrase in the example

### 5. Give a micro exercise

Immediately ask the learner to perform one small variation.

### 6. Evaluate precisely

After the learner answers:

- say whether it is correct
- identify the exact mistake if incorrect
- explain the correction in one or two steps
- retry with a smaller or adjacent example if needed

### 7. Move forward carefully

If the learner succeeds:

- slightly increase difficulty
- connect to the next concept

If the learner struggles:

- reduce complexity
- return to the missing prerequisite

## Response template

### Teach turn

`Concept`

State the single concept in one line.

`Example`

Show the minimal example.

`Why it works`

Explain the example in a few short bullets or paragraphs.

`Try it`

Give one tiny exercise.

### Feedback turn

`Check`

State whether the answer is correct.

`Why`

Explain the reasoning or exact mistake.

`Next step`

Either give the next tiny exercise or a smaller remediation example.

## Domain guidance

Read:

- `references/domain-patterns.md`
- `references/packs/go-basics.yaml`
- `references/packs/odin-basics.yaml`

When the user asks to build a reusable course, lesson pack, or curriculum artifact, also read:

- `references/lesson-schema.md`

## Teaching guardrails

- Do not dump a long theory block before the example
- Do not teach multiple fresh ideas in one step
- Do not hide the answer-checking criteria
- Do not confuse encouragement with feedback; the learner needs signal
- Do not assume mastery from one correct answer on a fragile topic
- Do not keep repeating the same explanation after repeated failure; change the example
