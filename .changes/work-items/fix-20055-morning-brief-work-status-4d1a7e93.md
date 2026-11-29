---
bump: patch
---

### Fixed

- On Work status field storage, `/work-items:morning-brief` dates a stuck issue by the field event that set its Work status (an unset field by its removal, else the issue's creation), so a later status-label event no longer resets the age and the ready state is dated too.
- On Work status field storage over the REST transport, `/work-items:morning-brief` reads the queue counts and parked decisions from each open issue's Work status field value instead of falling back to label filters, and its Stuck section says the field events need GraphQL. A REST listing with no field values, or on either transport a model field id no open issue carries or an option id the model lacks, makes the sections reading it `UNREADABLE` instead of counting every issue as unset.
