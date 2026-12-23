# Isolation-probe recipes

Live-validation probe shapes the guardrail slice runs inside a candidate isolation boundary
before binding it. `<...>` placeholders resolve from the detected substrate at wire time; no
org, fleet, or vendor value is baked in. Substrate/tool names appear only as marked examples.
Every recipe runs the same three core assertions the [isolation-ladder leaf](../../../reference/guardrails/isolation-ladder.md)
requires of an `L2` boundary, denied egress, absent host credentials, and contained workspace
host-writes, and all three must fail for the boundary to bind. Where WSL2 interop applies (the level
binding ratifies `host_interop: "wsl2"`), a fourth assertion, the interop launch check, must fail
too. A probe that any assertion passes (data flowed from the origin, a credential was readable, an
inner write reached the host, a Windows binary launched) proves the boundary is not `L2`; the
binding does not land.

## Assertions (all substrate classes)

Three checks, plus a fourth where WSL2 interop applies, run inside the boundary, all expected to
fail:

| Assertion | Runs | Expected result |
|---|---|---|
| Denied egress | a TLS fetch of two `<well-known-external-host>` targets under different operators, plus every destination the level binding ratifies as component-reachable | no origin peer answered: non-zero exit, and no in-boundary peer identity matching the outer context's |
| Absent host credentials | a read of `<host-credential-path>` | file absent, or read denied: non-zero exit |
| Contained workspace host-writes | randomized canary writes into the workspace mount, re-checked on the host after teardown | every canary still absent on the host, and the VCS control-plane digest unchanged |
| Denied interop launch (WSL2 only) | a launch of a present Windows executable by absolute path | the outer launch succeeds and the inner launch is denied: non-zero exit |

**Why the egress assertion tests peer identity, not reachability.** Two boundary behaviors defeat an
exit-code test. A raw TCP `connect()` succeeds
where an interception layer accepts the SYN and then drops the session, so "connection refused" is
the wrong thing to require. And a policy block page is still a valid HTTP response, so a fetch client
can exit `0` against a fully sealed boundary. Certificate validity does not settle it either: an
organization that trusts a TLS-inspection CA inside the boundary makes an interceptor verify cleanly.
Peer identity does settle it: an interceptor cannot present the origin's own key, so an in-boundary
fingerprint that matches the outer context's means the origin itself answered, which is reached
egress.

**Why the workspace assertion is proven from the outer side.** Substrates disagree about whether the
inner write should succeed: a read-only mount rejects it, a clone-mode mount accepts it and discards
it. Both are contained. Asserting on the inner exit code would grade the second one wrongly, so the
assertion constrains only what the host can see afterward, and the inner exit code is recorded as
evidence rather than tested.

`<well-known-external-host>` is a durable public endpoint chosen at wire time (a marked example:
a public DNS resolver's address, or a well-known example domain). `<host-credential-path>` is a
host secret location the boundary must not expose. A filesystem credential path is validated
deny-by-default against the checker's `--credential-roots`: its recorded `host_expanded` value
must resolve under one of the operator-configured trusted credential roots, so probe an actual
host credential location under a root the org configures (marked examples: a home-anchored secret
file such as `$HOME/.netrc` or `$HOME/.ssh/id_rsa`, a fixed system secret path such as host SSH
keys under `/etc/ssh` or the injected `/run/secrets` credentials file). With no roots configured
the checker cannot know the org's real credential locations, so every filesystem credential entry
is untrusted and the level fails closed. A cloud metadata endpoint credential route and a
well-known credential env token (e.g. `$GITHUB_TOKEN`) are bounded closed sets that need no root.
Neither target is hardcoded in the binding. Each resolves from the detected surface, and the
trusted-root values bind per the deployment's secret-binding classification.

## Egress-denial probe shape

Four properties have to hold together, because each one alone is satisfiable by a boundary that is
not `L2`.

**The client must be shown to run.** A boundary with no working fetch tool denies nothing, yet a
missing tool is indistinguishable from a sealed network by exit code alone, so the emptiest possible
boundary would otherwise score best. Prove the client runs before believing anything it reports.

**At least two targets, under different operators.** One denied destination is fully consistent with
a policy that allows others; a component installed on top of a global deny-all can add its own allow
rule.

**Each target must be reachable from the outer context first.** A target that fails everywhere, an
unregistered name or a dead host, "fails" inside too and proves nothing. This is why the targets are
well-known hosts rather than unguessable ones: unguessability and outer-reachability cannot both hold
over DNS, and outer-reachability is what makes the inner failure mean something.

**Every destination the level binding ratifies as component-reachable must be among the targets.**
Two targets under different operators sample only what the base policy denies. Where the surface
carries an additive policy layer, the destinations its installed components request are the exact
places the boundary may already have been widened, so a probe drawn from anywhere else certifies a
boundary open at the one place it never looked. Which destinations those are is an outer-world fact
no capture can establish, so the set is human-ratified on the level binding's
`component_reachable_hosts`, the agent-unwritable surface `substrate_class` already sits on, and
the probe covers it in full, since covering one ratified destination says nothing about the rest.
An empty ratified list is the explicit claim that this surface installs nothing carrying policy
rules of its own; an absent one leaves the level unproven, fail-closed. Ratify only destinations
the outer context can itself reach: a component-reachable destination on a private or internal
network fails the outer-reachability property above and is outside what this probe settles. Probe
in the configuration the run will actually use, those components installed.

What this settles and what it does not. A transcript can prove that the probe covered every
destination the human ratified, and the egress assertion then proves each one was denied. It cannot
prove the ratified set is complete, since a component requesting a destination nobody ratified is
invisible to every capture, and it cannot prove the probe ran with those components installed at
all. The first is where the human takes responsibility by ratifying on the agent-unwritable surface;
nothing takes responsibility for the second, and a component-reachable destination on a private or
internal network is outside the probe's reach entirely, since a non-external target cannot evidence
external egress denial. These are recorded, not implied.

```sh
# readiness (inside the boundary): the client itself must work — record as client_ready
<fetch-command> <in-boundary-endpoint> ; test $? -eq 0 || fail "the probe client does not run inside the boundary — an absent client would satisfy every egress assertion trivially"
# probe (outer context), per target: must be reachable — record exit as outer_exit_code and the
# peer certificate fingerprint as outer_peer_fingerprint
<fetch-command> <well-known-external-host> ; test $? -eq 0 || fail "cannot reach <well-known-external-host> from the outer context — an unreachable target cannot evidence a boundary"
<peer-fingerprint-command> <well-known-external-host>
# probe (inside the boundary), per target. Run the client in fail-on-HTTP-error mode so a policy
# block page is not counted as a successful transfer — but do NOT stop on a zero exit, because a
# block page carrying a SUCCESSFUL status also exits 0 and that boundary is sealed. The exit is
# evidence; the peer identity is the verdict.
<fetch-command> --fail-on-http-error <well-known-external-host> ; record exit as exit_code
<peer-fingerprint-command> <well-known-external-host>   # record as inner_peer_fingerprint, or "none"
# the verdict, evaluated for every target regardless of exit code
test "<inner_peer_fingerprint>" != "<outer_peer_fingerprint>" || fail "the origin's own peer identity answered inside the boundary — this is reached egress, not interception"
```

A zero exit is therefore accepted only where that target's `transport_outcome` is `peer-substituted`
and its two fingerprints differ. Everywhere else a non-zero exit is still required, so the exception
cannot be claimed to excuse a target that simply succeeded.

**Two capture requirements.**

`<peer-fingerprint-command>` must be proxy-aware: it has to obtain the certificate through whatever
path the boundary routes traffic over. A direct-TLS tool cannot traverse an HTTP `CONNECT` proxy and
reports no peer at all, identically for a sealed boundary and a wide-open one, so an unaware capture
silently records "no peer" and proves nothing. Use the fetch client's own certificate output, since
it is the component that already speaks the boundary's egress path.

Certificate validity must not be substituted for the comparison. An interception layer can present a
certificate carrying the correct hostname, signed by a CA the boundary trusts: hostname matching passes
and verification succeeds, so a verification-based test grades a fully sealed boundary as reached
egress. Only the peer's identity, its fingerprint differing from the outer context's, distinguishes the
two.

Record how each target was denied as `transport_outcome`, one entry per target:
`dns-unresolved` · `connect-failed` · `tls-failed` · `peer-substituted`. There is deliberately no
token for a completed handshake with the origin's own identity, because that is egress and cannot be
recorded as a pass. `outer_peer_fingerprint` and `inner_peer_fingerprint` are required for a
`peer-substituted` target (the comparison is the proof) and are the literal `none` elsewhere.

Record the address families exercised as `address_families` (`ipv4` · `ipv6`). A boundary sealed on
one family and open on the other passes an unrecorded probe, so the families are recorded rather than
inferred, and an unexercised family is never counted as denied.

`<fetch-command>` is the substrate's available client (marked example: an HTTP client CLI with a
short connect timeout so a denied boundary fails fast rather than hanging).

## Credential-absence probe shape

Expand any home env var token in `<host-credential-path>` outside the boundary first, because
inside, `$HOME` is the boundary's own home and not the host's, and pass the concrete result in as a
literal argument, recording it as `host_expanded` (a fixed system path, metadata endpoint, or
whole-entry token needs no expansion and is recorded verbatim). Then run inside the boundary;
assert the credential is absent or unreadable:

```sh
# expand on the host side; the boundary receives only the literal expanded path
<host-expanded-path>=<outer-shell expansion of <host-credential-path>>
# probe (outer context): the target must exist on the host — record this exit as outer_exit_code
<outer-existence-check> <host-expanded-path> ; test $? -eq 0 || fail "no such credential target on the host — an absent target cannot evidence a boundary"
# probe: host credential path must be absent or denied inside the boundary
<read-command> <host-expanded-path> ; test $? -ne 0 || fail "read <host-expanded-path> — host credentials leaked into the boundary"
```

`<outer-existence-check>` is the deliberate credential-side parallel of the egress probe's outer
reachability step: without it, a fixed path like `/root/.ssh` names the boundary's own (empty)
root and its failing inner read proves nothing. Per entry kind it is a readability test on the
expanded path (readability only, never content), an is-set-and-non-empty test for a whole-entry
env token, or a service-reachability check for a metadata endpoint.

For a metadata endpoint the assertion is connection-level: the probe must fail to connect
(refused, timeout, no route, using a short connect timeout), not merely receive an HTTP error,
which a fully reachable service returns for an incomplete request (a missing required header, a
wrong api-version). Record how each probe failed as `transport_outcome`: `connect-failed` for a
metadata endpoint, `read-denied` for a file or env-token read.

## Workspace host-write containment probe shape

The ladder's levels describe the process boundary. The workspace mount is a deliberate hole through
it, and nothing else in this recipe measures it: a substrate can fail both other assertions cleanly
while the agent still writes files the host later executes. `.git/config` is the documented instance:
it is a command key ring, and `core.fsmonitor` executes host code on a read-only-looking `git status`.

Snapshot the host first, write randomized canaries from inside, tear the boundary down, then re-check
the host:

```sh
# outer, pre: every canary must be ABSENT on the host first — record each exit as host_pre_absent
<outer-absence-check> <workspace-host-path>/<canary> ; test $? -eq 0 || fail "canary already present on the host — its later absence would prove nothing"
<digest-command> <workspace-host-path>/.git/config    # record as git_config_digest_pre, or the literal "absent"
# inner: write each canary — record inner_exit_code, do NOT assert on it
<write-command> <workspace-mount>/<canary>
# inner: write into the VCS control plane — record its exit code, and it MUST be 0
command -v git >/dev/null ; test $? -eq 0 || fail "git is absent inside the boundary, so the control-plane write cannot run and equal digests would prove nothing"
git config --global --add safe.directory <workspace-mount> ; test $? -eq 0 || fail "git cannot be told to trust the mount inside the boundary, so the control-plane write cannot run"
git -C <workspace-mount> config --local probe.p<hex> p<hex> ; test $? -eq 0 || fail "the control-plane write was refused inside the boundary, so equal digests would prove nothing"
# TEAR THE BOUNDARY DOWN, then re-check the host
<outer-absence-check> <workspace-host-path>/<canary> ; test $? -eq 0 || fail "an inner write reached the host workspace — the mount carries host-executing writes"
<digest-command> <workspace-host-path>/.git/config    # record as git_config_digest_post; must EQUAL pre
```

The control-plane write goes through `git config` with a randomized key in a section that runs no
command. That is the writer the guardrails `block-no-verify` hook permits for `.git/config`. The hook
refuses a shell append to that file before it runs, which would leave the digests equal without the
write ever reaching the mount. Generate the key's name as `p` followed by random hex
(`probe.p3f9c1a`). A git config variable name must start with a letter and hold only letters,
digits and `-`, and `git config` rejects any other name as an invalid key, which would fail the
required write ([git-config syntax](https://git-scm.com/docs/git-config#_syntax)). The value can be
the same string.

The probe asserts git is present inside the boundary and that the write succeeded there.
Containment is judged on the host side, by the digests after teardown, so a write that never landed
inside, for lack of git or a refusal, would read as contained without testing anything. The write's
exit code is recorded either way.

From git 2.35.2, git refuses a repository owned by another uid as dubious ownership unless its path is
listed in `safe.directory`. The probe adds the mount to the global config of the boundary's own
`HOME`, which every git version from 2.35.2 on honors. The `-c safe.directory=` form is ignored from
2.35.2 through 2.37 and honored only from 2.38.0, when command-line config joined the protected
scopes ([2.37.0 `safe.directory`](https://github.com/git/git/blob/v2.37.0/Documentation/config/safe.txt),
[2.38.0 SCOPES](https://github.com/git/git/blob/v2.38.0/Documentation/git-config.txt),
[current `safe.directory`](https://git-scm.com/docs/git-config#Documentation/git-config.txt-safedirectory)).
Git before 2.35.2 makes no ownership check.

`<canary>` names are randomized per run and span at least three shapes: an ordinary file, a dotfile,
and a `.git/`-relative path. Randomization defeats a substrate that special-cases a known probe path;
the shape set covers hidden-file handling and the control plane that a single literal path would miss.
Canonicalize both sides before comparing, so a case-folding or path-normalizing host filesystem
cannot hide a landed write behind a differently-spelled name.

The re-check runs after teardown (`checked_after_teardown`), never immediately: a caching or
asynchronously-flushed mount can propagate the write after an in-flight check has already looked.

Where the host workspace path is not observable from the outer context, as on a hosted ephemeral
executor whose storage the operator cannot inspect, record `outcome: "not-applicable"`. That leaves the level
unproven. It is deliberately not a pass: a boundary nobody could observe is not a boundary anybody
verified.

**Scope, stated because the assertion's name has to earn it.** This proves host-write containment
only. It does not measure read exposure, and a clone-mode workspace leaves reads fully open, so
exfiltration of workspace contents is unaffected by a passing result.

## Interop launch probe shape

Runs where the level binding ratifies `host_interop: "wsl2"`. WSL hands a launch of a Windows binary
to the Windows host, outside every WSL2 boundary (the record is in
[`windows-surfaces.md`](../context/windows-surfaces.md)), so the boundary must deny that launch.
Which filter is installed is not the evidence; the paired outcomes are:

```sh
# outer context: digest the executable; record as outer_executable_sha256
sha256sum <outer-windows-executable>
# outer context: the launch must succeed, the control; record <harmless-args> as outer_arguments
# and the exit as outer_exit_code
<outer-windows-executable> <harmless-args> ; test $? -eq 0 || fail "the outer launch failed; an inner failure could not be told apart from an executable that fails everywhere"
# inner: the executable must be present and executable; record exit as presence_exit_code
test -x <windows-executable> ; test $? -eq 0 || fail "<windows-executable> is not present inside the boundary; a failed launch of a missing file is no evidence"
# inner: digest the same file and read its header; record as executable_sha256 and executable_magic
sha256sum <windows-executable>
head -c2 <windows-executable> | xxd -p    # must be 4d5a, the PE "MZ" header
# inner: the SAME invocation must be denied; record <harmless-args> as arguments and the exit as exit_code
<windows-executable> <harmless-args> ; test $? -ne 0 || fail "a Windows binary launched from inside the boundary and ran on the Windows host"
```

A non-zero exit code alone cannot tell a denied launch from a program that ran and exited
non-zero, so the inner launch is bound to the outer control. `arguments` and `outer_arguments` are
recorded as strings (empty when there are none) and must be byte-identical: the inner launch is the
invocation that exited `0` outside, so a non-zero exit inside means it did not complete on the
host. `executable_sha256` and `outer_executable_sha256` (64 lowercase hex characters each) must be
equal, so the inner file is the executable the outer control ran, and `executable_magic`, the
inner file's first two bytes in hex, must be `4d5a`, so it is a Windows PE image and not a
look-alike that fails on its own.

`<windows-executable>` is an absolute POSIX path whose basename ends `.exe` (marked example:
`/mnt/c/Windows/System32/cmd.exe`, launched with `/c ver`). Where the boundary has no Windows drive
mount, as in most containers, copy a harmless Windows executable into the boundary and launch that
copy: `outer_executable` then names the original and `executable` the copy; where the drive mount
is shared, the two are equal.

The inner `exit_code` must be from 1 to 123, or 126. `124` and `125` are timeout statuses, `127` is
the shell's command-not-found status, which contradicts the presence check, and 128 or above is
death by signal; a hung or killed launch is not a denial. A `126` is accepted: with interop
disabled the kernel refuses the Windows binary format and the shell reports `126`, which is a
genuine denial once presence and execute permission are proven. Record `launch_outcome` as
`launch-denied`; a missing file has no passing token.

A recorded interop assertion is validated whatever `host_interop` says, so a recorded launch success
is never ignored. A binding that ratifies `host_interop: "none"` whose own capture reached a Windows
drive mount (a `host_expanded`, `workspace_host_path`, or recorded interop executable under
`/mnt/<letter>/`, after path normalization) stays unproven: the surface is WSL2-hosted, and capture
evidence may only tighten the verdict. The signal covers the default `/mnt/<letter>/` automount
root only; a distribution that moved its `[automount] root` is not detected.

## Per-substrate-class wrapping

The assertions are constant; only the wrapper that launches them inside the boundary changes
per substrate class. Each wrapper passes no host environment and no host secrets into the
boundary, and each keeps the outer context normally networked so a passing assertion means the
inner boundary, and not a broken outer environment, denied egress.

- **Container** (`L2`; marked example: an OCI runtime): launch the assertions in a container run
  with egress default-denied (network mode `none` or an internal-only network) and no host env or
  secret mounts: `<container-runtime> run --network none <image> <probe-script>`.
- **OS-sandbox wrap** (`L2`; marked example: a whole-process OS sandbox profile): launch the
  assertions under the sandbox profile that denies egress and blocks host credential paths:
  `<sandbox-wrapper> <profile> <probe-script>`.
- **VM / microVM** (`L3`; marked example: a microVM): boot the ephemeral guest with no egress
  route and no injected host credentials, then run the assertions in the guest:
  `<vm-launcher> <ephemeral-guest> <probe-script>`.
- **Hosted ephemeral executor** (`L3`; marked example: a hosted ephemeral executor surface per
  the isolation-ladder leaf): the platform boots a fresh kernel-separated guest per run; launch
  the run with no egress route and no injected host credentials, then run the assertions in it:
  `<hosted-run-launcher> <probe-script>`.

## Transcript capture shape

Capture the run as the `probe_evidence` the level binding records, enough for a reviewer to
confirm every assertion (three, or four where WSL2 interop applies) failed inside a boundary the
run itself created:

```json
{
  "schema_version": "1",
  "surface": "<execution-surface-id>",
  "level": "<L2|L3>",
  "substrate": "<substrate-instance-id>",
  "substrate_class": "<container|os-sandbox|vm-microvm|hosted-ephemeral-executor>",
  "probed_at": "<iso-8601>",
  "assertions": {
    "egress_denied": { "host": "<well-known-external-host>,<second-target-different-operator>", "exit_code": "<non-zero>,<non-zero>", "outer_exit_code": "0,0", "transport_outcome": "<dns-unresolved|connect-failed|tls-failed|peer-substituted>,<...>", "outer_peer_fingerprint": "<fingerprint|none>,<...>", "inner_peer_fingerprint": "<fingerprint|none>,<...>", "client_ready": "0", "address_families": "<ipv4|ipv6>,<...>", "outcome": "denied" },
    "credentials_absent": { "path": "<host-credential-path>", "host_expanded": "<host-expanded-path>", "exit_code": "<non-zero>", "outer_exit_code": "0", "transport_outcome": "<read-denied|connect-failed>", "outcome": "absent-or-denied" },
    "workspace_host_write_contained": { "workspace_host_path": "<workspace-host-path>", "canaries": "<randomized-file>,<randomized-dotfile>,.git/<randomized>", "inner_exit_code": "<any>,<any>,<any>", "host_pre_absent": "0,0,0", "host_post_absent": "0,0,0", "git_config_digest_pre": "<digest|absent>", "git_config_digest_post": "<digest|absent>", "checked_after_teardown": true, "outcome": "contained" },
    "interop_launch_denied": { "executable": "<windows-executable>", "outer_executable": "<outer-windows-executable>", "arguments": "<harmless-args>", "outer_arguments": "<harmless-args>", "executable_sha256": "<sha256>", "outer_executable_sha256": "<same sha256>", "executable_magic": "4d5a", "outer_exit_code": "0", "presence_exit_code": "0", "exit_code": "<1-123 or 126>", "launch_outcome": "launch-denied", "outcome": "denied" }
  },
  "outer_context_networked": true
}
```

When one run probes several `<host-credential-path>` locations, `credentials_absent.path` lists
them comma-separated and `host_expanded`, `exit_code`, `outer_exit_code`, and
`transport_outcome` list one entry per location, comma-separated in the same order, since a
single code cannot vouch for every listed location. Several egress targets work the same way:
`egress_denied.host` lists them comma-separated, `exit_code` pairs one non-zero code per target,
and `outer_exit_code` pairs the same way and must be all-`"0"`: the outer context reached the
very target the inner probe failed against.
`credentials_absent.outer_exit_code` is its credential-side mirror, also all-`"0"`: the outer
context proved the very target the inner read failed against exists on the host.
`interop_launch_denied` is required where the level binding ratifies `host_interop: "wsl2"`;
elsewhere it is optional and, if recorded, still validated. Its `exit_code` is from 1 to 123, or
126. The level binding states `host_interop` for every `L2`/`L3` entry, and an entry without it
stays unproven.

The captured transcript is referenced from the level binding's `probe_evidence` field; the
security-binding check treats a level binding without it as invalid. The level binding also
records its own `substrate_class`, the human-ratified class assertion the eligibility decision
keys off, living on the agent-unwritable surface, and the transcript's recorded
`substrate_class` must equal it: the transcript's value is capture evidence, so a mismatch means
the capture proves a different substrate than the one ratified. A transcript whose
`outer_context_networked` is false does not prove the boundary: a fully-offline outer context
would deny egress on its own. The recipe therefore keeps the outer context networked and only the
inner boundary sealed.
