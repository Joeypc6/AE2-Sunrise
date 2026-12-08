# <Addon> for Sunrise: parity with Java <Addon> <version>

Audited <YYYY-MM-DD> against <Addon> <version> (`<branch>` @ `<commit>`), on the current source for Sunrise Dev <date> (`<build>`).

**Parity: <N>%** (<same> of <total> rows are Same).

| Status | Rows |
|---|---:|
| Same | 0 |
| deliberate difference | 0 |
| engine-blocked | 0 |
| missing | 0 |
| untested | 0 |

Statuses: **Same** works as in Java, from code and a recorded in-game test. **deliberate difference** works, but differs from Java on purpose. **engine-blocked** needs something Sunrise doesn't offer yet. **missing** is not there. **untested** is ported but has no recorded in-game test, or changed since its last one.

Parity counts only Same rows, so untested rows count against it. A row leaves untested only on in-game evidence; `cargo test` and `cargo build` alone don't count.

Evidence: <which in-game tests and rounds back the Same rows>. Linux VM runs are not counted as evidence; in-game tests count only on the Windows PC. Block and item rows are matched id by id against the jar.

Every row uses exactly one of the five statuses above. Notes for deliberate difference, engine-blocked and missing rows say what differs or what is needed, with a link to the Sunrise issue where there is one.

## Block

| Feature | Status | Notes |
|---|---|---|
| <Name> (`<modid>:<id>`) | untested | |

## Item

| Feature | Status | Notes |
|---|---|---|
| <Name> (`<modid>:<id>`) | untested | |

## <Topic, e.g. Network, Storage, Screens, Autocrafting, Integration, Config>

| Feature | Status | Notes |
|---|---|---|
| <Behaviour> | untested | |
