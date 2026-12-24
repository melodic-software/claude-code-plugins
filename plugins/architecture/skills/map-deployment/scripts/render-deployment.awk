function reason_prose(r) {
  if (r == "live-state-requested") return "A live-state comparison was requested. No live adapter is shipped, and committed IaC was not read. No diagram was drawn."
  if (r == "partial-read") return "More than one IaC tool is declared, and at least one has no shipped adapter. Drawing the shipped subset would be a partial read. No diagram was drawn."
  if (r == "adapter-not-shipped") return "The only IaC tools in this repository have no shipped adapter. No diagram was drawn."
  if (r == "no-mapped-container") return "The IaC readers found resources they do not map and placed no container, so an environment drawn from them would look like a full read. The resource types are listed below. No diagram was drawn."
  if (r == "no-declared-iac") return "No Compose file, Kubernetes manifest, Terraform configuration, Bicep file, ARM template, CloudFormation template, or Pulumi YAML program was found in tracked files. No diagram was drawn."
  if (r ~ /^(cloudformation|pulumi)-unreadable/) return "The named CloudFormation or Pulumi YAML file did not parse (an anchor or alias, a merge key, a duplicate key, a tab in the indentation, more than one document, or an unclosed flow collection). It was not half-read. No diagram was drawn."
  if (index(r, "cloudformation-transform-unread:") == 1) return "The named template declares a Transform (SAM or a macro), which rewrites the template before it is deployed and cannot be read as text. The template was not half-read. No diagram was drawn."
  if (index(r, "cloudformation-stack-unread:") == 1) return "The named template declares a nested AWS::CloudFormation::Stack resource, which this reader does not follow. The template was not half-read, and the template location is not printed. No diagram was drawn."
  if (index(r, "cloudformation-parameters-unpaired:") == 1) return "The named JSON parameter file has no <name>.<env>.json pairing beside its template, and the repository does not hold exactly one CloudFormation template. Its template was not guessed. No diagram was drawn."
  if (index(r, "terraform-unreadable") == 1) return "The named Terraform file did not parse (an unclosed block, string, comment, or heredoc). It was not half-read. No diagram was drawn."
  if (index(r, "terraform-module-unread:") == 1) return "The named module call has a remote source, or a local source with no tracked configuration. Its resources cannot be read from this repository, so the root was not half-read. The source is not printed. No diagram was drawn."
  if (index(r, "terraform-orphan-tfvars:") == 1) return "The named tfvars file has no Terraform configuration at or above its directory, so it belongs to no root. No diagram was drawn."
  if (r ~ /^(bicep|arm)-unreadable/) return "The named Bicep or ARM file did not parse (an unclosed block, string, or comment, or a statement this reader does not know). It was not half-read. No diagram was drawn."
  if (index(r, "bicep-module-unread:") == 1) return "The named module has a registry or template-spec source, or a local source that is not a tracked template. Its resources cannot be read from this repository, so the template was not half-read. The source is not printed. No diagram was drawn."
  if (index(r, "bicep-param-unread:") == 1) return "The named .bicepparam file uses none, extends another file, or names a template that is not tracked here, so its environment has no template to read. No diagram was drawn."
  if (index(r, "arm-parameters-unpaired:") == 1) return "The named JSON parameters file has no <name>.bicep or <name>.json beside it, and its directory does not hold exactly one template. Its template was not guessed. No diagram was drawn."
  if (r ~ /^(bicep|arm)-deployment-unread:/) return "The named template declares a nested Microsoft.Resources/deployments resource, which this reader does not follow. The template was not half-read. No diagram was drawn."
  if (r == "not-a-git-repository") return "The subject is not a git repository, so tracked IaC cannot be separated from untracked files. No diagram was drawn."
  if (r == "compose-unreadable" || r == "kubernetes-unreadable") return "A shipped manifest used a construct this adapter does not read (a tab, or a template marker in a name, image, namespace, replicas, or kind field). No diagram was drawn."
  if (r == "containers-unreadable") return "containers.json was present and is not a schema_version 1 catalog. It was not half-read. No diagram was drawn."
  if (index(r, "compose-not-mergeable:") == 1) return "The named Compose file has no declared place in a merge (a variant beside a base with no COMPOSE_FILE order, an override with no base, a second base) or uses a !reset or !override tag this adapter does not merge. It was not guessed. No diagram was drawn."
  if (r == "unknown-environment") return "A requested environment (--env or --diff) is not in the record. No diagram was drawn."
  return "The record refused to draw a diagram."
}
function check_requested_environments(   i, r, nreq, req, found) {
  exit_code = 0
  if (status == "drawn") {
    nreq = split(env_filter "\n" diff_a "\n" diff_b, req, "\n")
    for (r = 1; r <= nreq; r++) {
      if (req[r] == "") continue
      found = 0
      for (i = 1; i <= ne; i++) if (env_name[i] == req[r]) found = 1
      if (!found) { status = "refused"; reason = "unknown-environment"; exit_code = 3; break }
    }
  }
}
function write_heading() {
  reason = safe(reason)
  print "# Deployment" > md
  print "" > md
  print "Generated on " safe(generated) "." > md
  print "" > md
  print "Subject: " safe(subject) "." > md
  print "" > md
  print "Status: " status "." > md
  print "" > md
  if (status == "refused") {
    print "Reason: " reason "." > md
    print "" > md
    print reason_prose(reason) > md
    print "" > md
  } else {
    print "Dialect: " dialect ", from diagram_dialect.system." > md
    print "" > md
    if (env_filter != "") { print "Environment: " safe(env_filter) "." > md; print "" > md }
  }
}
function write_tools(   i, item) {
  print "## Tools" > md
  print "" > md
  nt = count["tools"] + 0
  if (nt == 0) print "None." > md
  else {
    print "| Name | Shipped | Evidence |" > md
    print "|---|---|---|" > md
    for (i = 1; i <= nt; i++) {
      item = held["tools", i]
      print "| " safe(jget(item, "name")) " | " safe(jget(item, "shipped")) " | " safe(jget(item, "evidence")) " |" > md
    }
  }
  print "" > md
}
function write_unmapped(   i, item) {
  nu = count["unmapped"] + 0
  if (nu > 0) {
    print "## Unmapped resources" > md
    print "" > md
    print "Parsed and not drawn: the readers have no mapping for these resource types." > md
    print "" > md
    print "| Tool | Resource type | Evidence |" > md
    print "|---|---|---|" > md
    for (i = 1; i <= nu; i++) {
      item = held["unmapped", i]
      print "| " safe(jget(item, "tool")) " | " safe(jget(item, "type")) " | " safe(jget(item, "evidence")) " |" > md
    }
    print "" > md
  }
}
function write_environments(   i) {
  print "## Environments" > md
  print "" > md
  for (i = 1; i <= ne; i++) print "- " safe(env_name[i]) > md
  print "" > md
}
function write_diff(   i, item, L, R, rows, kinds) {
  print "## Diff" > md
  print "" > md
  if (diff_a == "") {
    print "No --diff was requested. Declared differences between environments are listed when two environments were collected." > md
    print "" > md
  }
  for (i = 1; i <= ndiffs; i++) {
    item = held["diffs", i]
    L = jget(item, "left"); R = jget(item, "right")
    if (diff_a != "" && !((L == diff_a && R == diff_b) || (L == diff_b && R == diff_a))) continue
    if (env_filter != "" && L != env_filter && R != env_filter) continue
    shown_d++
    rows[shown_d] = "| " safe(jget(item, "change")) " | " safe(L) " / " safe(R) " | " safe(jget(item, "tool")) " | " safe(jget(item, "container")) " | " safe(jget(item, "detail")) " |"
  }
  kinds = "container added or removed, image, replicas, ports, network or Ingress added or removed, compute node added, removed or of another type (Terraform, Bicep, ARM, CloudFormation, Pulumi), network exposure or port or Ingress host, parameter added or removed, parameter value, secret parameter differs (the value is never printed)"
  if (shown_d == 0) {
    print "No differences of these kinds: " kinds "." > md
  } else {
    print "Kinds compared: " kinds "." > md
    print "" > md
    print "| Change | Environments | Tool | Container | Detail |" > md
    print "|---|---|---|---|---|" > md
    for (i = 1; i <= shown_d; i++) print rows[i] > md
  }
  print "" > md
}
function index_placements(   n, p, item, pit, cid, cnode) {
  np = count["placements"] + 0
  nn = count["nodes"] + 0
  nr = count["relationships"] + 0
  drawn_p = 0
  for (n = 1; n <= nn; n++) {
    item = held["nodes", n]
    n_env[n] = jget(item, "env"); n_id[n] = jget(item, "id"); n_compute[n] = (jget(item, "kind") == "compute")
    if (n_compute[n]) cnode[n_env[n] SUBSEP n_id[n]] = 1
  }
  for (p = 1; p <= np; p++) {
    pit = held["placements", p]
    p_env[p] = jget(pit, "env"); p_container[p] = jget(pit, "container")
    cid = jget(pit, "compute")
    if (cid != "" && ((p_env[p] SUBSEP cid) in cnode)) { host[p] = cid; hosts[p_env[p] SUBSEP cid] = 1 }
  }
}
function write_containers(   i, item, nc) {
  nc = count["catalog"] + 0
  print "## Containers" > md
  print "" > md
  if (nc == 0) {
    print "map-containers output was not present. Container names came from the IaC." > md
    print "" > md
  } else {
    print "| Name | Placed by the IaC that was read |" > md
    print "|---|---|" > md
    for (i = 1; i <= nc; i++) {
      item = held["catalog", i]
      print "| " safe(jget(item, "catalog")) " | " safe(jget(item, "placed")) " |" > md
    }
    print "" > md
  }
}
function list_shipped_tools(   i) {
  tools = ""
  for (i = 1; i <= nt; i++) {
    if (jget(held["tools", i], "shipped") != "yes") continue
    tools = (tools == "" ? jget(held["tools", i], "name") : tools "," jget(held["tools", i], "name"))
  }
  if (tools == "") tools = "none"
  tools = safe(tools)
}
BEGIN {
  read_record()
  list_environments()
  check_requested_environments()
  write_heading()
  write_tools()
  write_unmapped()
  if (reason == "unknown-environment") {
    write_environments()
  }
  ndiffs = count["diffs"] + 0
  shown_d = 0
  if (status != "refused") {
    write_diff()
    print "## Diagram" > md
    print "" > md
    index_placements()
    if (dialect == "c4-plantuml") {
      write_plantuml()
    } else if (dialect == "likec4") {
      write_likec4()
    } else {
      print "No C4 view is drawn: diagram_dialect.system is unset (no C4 view emitted). The tables here come from the record." > md
      print "" > md
      for (p = 1; p <= np; p++) {
        e = jget(held["placements", p], "env")
        if (env_filter == "" || e == env_filter) drawn_p++
      }
    }
    write_containers()
  }
  list_shipped_tools()
  printf "deployment: status=%s reason=%s tools=%s environments=%d placements=%d diffs=%d dialect=%s unmapped=%d\n", \
    status, (reason == "" ? "none" : reason), tools, ne, drawn_p + 0, shown_d + 0, dialect, nu
  exit exit_code
}
