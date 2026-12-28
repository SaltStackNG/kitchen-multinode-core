# Examples

| Example | Runnable | Shows |
|---|---|---|
| [two-node-fake](two-node-fake/kitchen.yml) | yes, no infrastructure | three-node stand, `requires`, controller, Lifecycle API through a provisioner, two suites in parallel |
| [kubevirt-salt](kubevirt-salt/kitchen.yml) | no (plugins do not exist yet) | target configuration from Architecture v6 with the implemented topology and requirements syntax |

## Run the fake example

```bash
bundle config set --local path vendor/bundle
bundle install
cd examples/two-node-fake
RUBYLIB=../../spec/fixtures/prototype/plugins:../../lib bundle exec kitchen test -c 2
```

`kitchen list`, `create`, `converge`, `verify` and `destroy` work the same way. State and stands live in `examples/two-node-fake/.kitchen/` (ignored by git).

The fake plugins in `spec/fixtures/prototype/plugins/` are complete reference implementations of the Native contract and pass the contract testing SDK; see the [plugin author guide](../docs/plugin-author-guide.md).

Both examples are exercised by `spec/integration/examples_spec.rb`.
