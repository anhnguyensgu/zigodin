# Lesson schema

## Minimal schema

```yaml
id: subject/topic/concept
title: Short lesson title
subject: programming
concept: loops repeat a block of work
prerequisites: []
example:
  prompt: |
    package main
    import "fmt"
  expected_result: |
    output
explanation:
  - line_or_step: part of the example
    note: why it matters
exercise:
  prompt: Make one small change.
  expected_answer: What a correct answer should contain.
  hint: Minimal nudge.
common_mistakes: []
advance_to: []
remediate_to: []
```

## Authoring rules

- Keep one concept per lesson
- Keep the example minimal
- Make the exercise a small variation of the example
- Define what counts as correct
- Record common mistakes if the topic is error-prone
