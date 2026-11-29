# Release plan

> [!NOTE]
> FreeMDStudio renders **diagrams**, math and code.

## Flow

```mermaid
flowchart LR
  A[Write] --> B{Review}
  B -->|ok| C[Publish]
  B -->|changes| A
```

## Math

Inline $E = mc^2$ and a block:

$$
\int_0^1 x^2\,dx = \frac{1}{3}
$$

## Code

```python
def greet(name: str) -> str:
    # say hello
    return f"Hello, {name}!"  # 42
```

## Tasks

- [ ] First task
- [x] Done task

> [!WARNING]
> Back up your files.

A footnote here.[^1]

[^1]: This is the footnote.
