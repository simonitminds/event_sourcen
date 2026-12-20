# Architecture Decision Records

| Number | Title | Status | Affects |
| ------ | ----- | ------ | ------- |
| 0001 | [Postgres Event Persistence and Ordering][0001] | Accepted | `storage`, `aggregate-server`, `projections` |
| 0002 | [Event Codec and Pure Aggregate Fold][0002] | Accepted | `storage`, `domain-core`, `aggregate-server` |
| 0003 | [Command Routing and Aggregate Server Lifecycle][0003] | Accepted | `router`, `aggregate-server`, `domain-core` |

[0001]: 0001-postgres-event-persistence.md
[0002]: 0002-event-codec-and-aggregate-fold.md
[0003]: 0003-command-routing-and-aggregate-server.md
