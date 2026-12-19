# Cross-repo fixture parity (#170)

`concepts/parity-demo.yaml` and `expected.json` are mirrored **verbatim** in:

- `glossarist-js/test/fixtures/parity/`
- `glossarist-ruby/spec/fixtures/parity/`

Both SDKs parse the canonical dataset concept with their own reader and project
the model to `expected.json`. A change to the fixture or the snapshot must land
in both repositories in the same change; each CI fails when its SDK's projection
drifts from the snapshot.
