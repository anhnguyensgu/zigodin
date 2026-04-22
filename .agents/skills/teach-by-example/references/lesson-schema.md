# Lesson schema

Use this when the user wants reusable lesson packs, a curriculum, or generated teaching content stored in files.

## Minimal schema

```yaml
id: subject/topic/concept
title: Short lesson title
subject: programming
concept: loops repeat a block of work
prerequisites:
  - subject/topic/prereq
example:
  prompt: |
    package main

    import "fmt"

    func main() {
        for i := 1; i <= 3; i++ {
            fmt.Println(i)
        }
    }
  expected_result: |
    1
    2
    3
explanation:
  - line_or_step: "for i := 1; i <= 3; i++"
    note: "Initialize, test, and increment the loop counter."
  - line_or_step: "fmt.Println(i)"
    note: "This runs once per loop iteration."
exercise:
  prompt: Change the loop so it prints 2 through 4.
  expected_answer: |
    for i := 2; i <= 4; i++ {
        fmt.Println(i)
    }
  hint: Change the starting and ending values.
common_mistakes:
  - Starting at 0 by habit
  - Using < 4 instead of <= 4 without adjusting the end value
advance_to:
  - subject/topic/nested-loops
remediate_to:
  - subject/topic/printing-values
```

## Authoring rules

- Keep one concept per lesson
- Keep the example minimal
- Make the exercise a small variation of the example
- Define what counts as correct
- Record common mistakes if the topic is error-prone
- Include both advance and remediation paths when possible

## Sequence design

When designing a curriculum:

1. identify atomic concepts
2. order them by prerequisites
3. attach one example and one check to each
4. use remediation links for predictable failure points

## Good lesson test

A lesson is well-formed if:

- the learner can attempt the exercise without more theory
- the checker can say exactly why an answer is right or wrong
- the next lesson depends naturally on this one
