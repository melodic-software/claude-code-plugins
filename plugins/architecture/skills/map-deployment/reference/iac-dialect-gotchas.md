# map-deployment: IaC dialect gotchas

- **CloudFormation and Pulumi values are resolved, never evaluated.** A parameter or config value
  resolves only through the sources SKILL.md `## Build the record` lists. Every other function (`Fn::If`, `Fn::FindInMap`,
  `Fn::Join`, `GetAtt`, a pseudo parameter such as `AWS::Region`, `fn::join`, a Pulumi variable) is
  recorded as `unresolved:<text>`. A resource `Condition`, `Mappings`, and `Fn::ForEach` are not
  applied, so a conditional resource is drawn in every environment. Only the ECS types SKILL.md `## Build the record` lists are
  mapped: an EKS cluster, a Lambda, or an `aws:eks` or `kubernetes:` Pulumi resource is not drawn,
  and its type is listed under `## Unmapped resources`. A service whose task definition is not
  declared in the same template is placed as one container whose image is
  `unresolved:taskDefinition`. YAML parameter files and CloudFormation git-sync deployment files
  are not read.
- **CloudFormation and Pulumi secrets.** A parameter with `NoEcho: true`, any value holding a
  `{{resolve:...}}` dynamic reference, every container `Secrets` entry, a Pulumi `config` key with
  `secret: true`, a `secure:` stack value, a `fn::secret` wrapper, and a parameter or config key
  whose name names a credential are redacted wherever they land, including in a name, image or
  port. A secret that differs between two environments is reported as differing, and neither value
  is printed.
- **CloudFormation template shape.** The reader takes a YAML short-form tag (`!Ref`, `!Sub`,
  `!GetAtt`) as its long form (`Ref`, `Fn::Sub`, `Fn::GetAtt`), so a YAML and a JSON template
  record the same values, and resolves a `Ref` to a parameter from the sources SKILL.md `## Build the record` lists. A
  service is read from the `AWS::ECS::Service` properties `Cluster`, `DesiredCount`, `ServiceName`
  and `TaskDefinition`. Pointer: when checking those forms or property names, fetch
  [`Ref` § Declaration](https://docs.aws.amazon.com/AWSCloudFormation/latest/TemplateReference/intrinsic-function-reference-ref.html#ref-declaration),
  [§ Return value](https://docs.aws.amazon.com/AWSCloudFormation/latest/TemplateReference/intrinsic-function-reference-ref.html#ref-return-value),
  [`Fn::Sub` § Declaration](https://docs.aws.amazon.com/AWSCloudFormation/latest/TemplateReference/intrinsic-function-reference-sub.html#intrinsic-function-reference-sub-declaration),
  [`Fn::GetAtt` § Declaration](https://docs.aws.amazon.com/AWSCloudFormation/latest/TemplateReference/intrinsic-function-reference-getatt.html#getatt-declaration)
  and `AWS::ECS::Service` [§ Cluster](https://docs.aws.amazon.com/AWSCloudFormation/latest/TemplateReference/aws-resource-ecs-service.html#cfn-ecs-service-cluster),
  [§ DesiredCount](https://docs.aws.amazon.com/AWSCloudFormation/latest/TemplateReference/aws-resource-ecs-service.html#cfn-ecs-service-desiredcount),
  [§ ServiceName](https://docs.aws.amazon.com/AWSCloudFormation/latest/TemplateReference/aws-resource-ecs-service.html#cfn-ecs-service-servicename)
  and [§ TaskDefinition](https://docs.aws.amazon.com/AWSCloudFormation/latest/TemplateReference/aws-resource-ecs-service.html#cfn-ecs-service-taskdefinition)
  live.
- **CloudFormation parameters and secrets.** The redaction and resolution rules above read
  `NoEcho`, `Default` and the `{{resolve:...}}` forms. Pointer: when checking what those mean or
  how a dynamic reference is written, fetch
  [Parameters § Properties](https://docs.aws.amazon.com/AWSCloudFormation/latest/UserGuide/parameters-section-structure.html#parameters-section-structure-properties)
  and
  [Dynamic references](https://docs.aws.amazon.com/AWSCloudFormation/latest/UserGuide/dynamic-references.html#dynamic-references)
  live. The reader takes a JSON file as a parameter file when it is a
  `ParameterKey`/`ParameterValue` array, or an object whose first key is `Parameters` with no
  `Resources`. The pairing rules in SKILL.md `## Build the record` that tie a parameter file to an environment are this
  skill's own.
- **Pulumi YAML program and stack shape.** The reader maps the project file's `runtime`, the
  program's `resources`, `variables` and `outputs`, `config` items, `${...}` interpolation and the
  `fn::toJSON`, `fn::secret` and `fn::join` forms. Pointer: when checking those forms, fetch
  [project file § Attributes](https://www.pulumi.com/docs/concepts/projects/project-file/#attributes), [§ Runtime options](https://www.pulumi.com/docs/concepts/projects/project-file/#runtime-options),
  and the YAML language reference's [§ Config](https://www.pulumi.com/docs/iac/languages-sdks/yaml/yaml-language-reference/#config), [§ Interpolation](https://www.pulumi.com/docs/iac/languages-sdks/yaml/yaml-language-reference/#interpolation),
  [§ Built-in variables](https://www.pulumi.com/docs/iac/languages-sdks/yaml/yaml-language-reference/#built-in-variables), [§ fn::toJSON](https://www.pulumi.com/docs/iac/languages-sdks/yaml/yaml-language-reference/#fntojson),
  [§ fn::secret](https://www.pulumi.com/docs/iac/languages-sdks/yaml/yaml-language-reference/#fnsecret) and [§ fn::join](https://www.pulumi.com/docs/iac/languages-sdks/yaml/yaml-language-reference/#fnjoin) live.
  The reader takes each `Pulumi.<stack>.yaml` as one environment, resolves a `${key}` from
  `<project>:<key>`, then `<key>`, and treats a `secure:` value as a secret. It reads an
  `aws:ecs:Service`'s `cluster`, `taskDefinition`, `desiredCount` and `name`, and an
  `aws:ecs:TaskDefinition`'s `containerDefinitions` as `fn::toJSON` over a list of containers with
  `name`, `image` and `portMappings` (`containerPort`). The `<project>:<key>`-then-`<key>` lookup
  is this skill's own rule: it reads the project's namespace first so a key the stack file
  writes under the project wins over a bare one. Pointer: when checking the `secure:` form, fetch
  [secrets § Encrypted secrets in configuration data](https://www.pulumi.com/docs/iac/concepts/secrets/#secrets)
  live; when checking an ECS input, fetch the
  [`aws.ecs.Service` § Inputs](https://www.pulumi.com/registry/packages/aws/api-docs/ecs/service/#inputs)
  and [`aws.ecs.TaskDefinition` § Inputs](https://www.pulumi.com/registry/packages/aws/api-docs/ecs/taskdefinition/#inputs)
  live.
- **Bicep and ARM values are resolved, never evaluated.** A parameter resolves from a module
  `params` argument, then the environment's parameters file, then its default, and `${name}` inside
  a Bicep string the same way. An ARM value resolves only when it is exactly
  `[parameters('<name>')]`; `[[` opens a literal. A parameter marked `@secure()`, typed
  `securestring` or `secureobject`, given a Key Vault `reference`, or named for a credential is
  redacted wherever it lands, as is a `secretRef` or `secureValue` env entry. Every var, function, and conditional is recorded
  as `unresolved:<expression>`. A `for` or `copy` loop is placed once, an `if` or `condition` is
  ignored, a `resourceId` with scope arguments matches nothing, and `Microsoft.App/jobs` is not
  mapped. A child resource nested in its parent (a Bicep `resource` inside a body, an ARM
  `resources` array inside a resource) is listed under its full type, such as
  `Microsoft.Storage/storageAccounts/blobServices`. A `Microsoft.Web/sites/slots` nested in its site,
  or naming it as its Bicep `parent`, whose fx version reads `DOCKER|` is the exception: it places
  the container `<site>/<slot>`, its full resource name, on the site's `serverFarmId`, with its own
  `appSettings`. Any other slot, including a top-level ARM one, is listed. A container app or container
  group whose containers are an expression, an empty list, or absent places one container named for
  the resource, its image `unresolved:<expression>` or `unresolved:containers`. Every other resource
  type, and a site whose fx version does not read `DOCKER|` (listed as `Microsoft.Web/sites`), is
  listed under `## Unmapped resources`.
- **Bicep module and parameter file forms.** The reader tells a local module path from a registry
  or template-spec source, and pairs a `.bicepparam` file with its template through its `using`
  line. Pointer: when checking which module paths are local or how a parameters file names
  its template, fetch [Bicep modules § Path to a module](https://learn.microsoft.com/azure/azure-resource-manager/bicep/modules#path-to-a-module)
  ([§ Local file](https://learn.microsoft.com/azure/azure-resource-manager/bicep/modules#local-file), [§ File in registry](https://learn.microsoft.com/azure/azure-resource-manager/bicep/modules#file-in-registry), [§ File in template spec](https://learn.microsoft.com/azure/azure-resource-manager/bicep/modules#file-in-template-spec))
  and [parameter files § Define parameters file](https://learn.microsoft.com/azure/azure-resource-manager/bicep/parameter-files#define-parameters-file) and [§ Extendable parameters file](https://learn.microsoft.com/azure/azure-resource-manager/bicep/parameter-files#extendable-parameters-file)
  live.
- **ARM expressions are bracketed strings.** The reader resolves only `[parameters('<name>')]`
  and reads `[[` as a literal. Pointer: when checking the expression and escape rules, fetch
  [template expressions § Escape characters](https://learn.microsoft.com/azure/azure-resource-manager/templates/template-expressions#escape-characters)
  live.
- **A nested child resource carries one type segment.** The reader lists a child nested in its
  parent under the parent's full type plus the child's segment (`Microsoft.Web/sites/slots`).
  Pointer: when checking how a nested child writes its type, fetch
  [Bicep child resource name and type § Within parent resource](https://learn.microsoft.com/azure/azure-resource-manager/bicep/child-resource-name-type#within-parent-resource) and
  [ARM child resource name and type § Within parent resource](https://learn.microsoft.com/azure/azure-resource-manager/templates/child-resource-name-type#within-parent-resource)
  live.
- **A slot with its own image is placed on its site's plan.** A `DOCKER|` slot places as
  `<site>/<slot>` on the site's App Service plan, naming it by its full resource name, whether it is
  nested in the site or names it with a Bicep `parent`. **Pointer**: when deciding how a child's full
  name is written, or where a slot runs, fetch
  [Bicep child resource name and type § Full resource name outside parent](https://learn.microsoft.com/azure/azure-resource-manager/bicep/child-resource-name-type#full-resource-name-outside-parent),
  [ARM child resource name and type § Outside parent resource](https://learn.microsoft.com/azure/azure-resource-manager/templates/child-resource-name-type#outside-parent-resource) and
  [App Service plans § Considerations for running and scaling an app](https://learn.microsoft.com/azure/app-service/overview-hosting-plans#considerations-for-running-and-scaling-an-app)
  live.
- **Terraform values are resolved, never evaluated.** `var.X` resolves from a module call argument,
  then the root's tfvars files, then the variable `default`, and `${var.X}` inside a string the
  same way. A variable declared `sensitive = true`, or named for a credential, is redacted wherever
  it lands. Everything else, such as locals, functions other than `jsonencode`, conditionals,
  for-expressions, `file()`, and `templatefile()`, is recorded as `unresolved:<expression>`. `count`
  and `for_each` are not expanded (the resource is placed once), a `dynamic` block is not read, and
  an env list built by an expression records no parameters. A container app, Cloud Run service, or
  Kubernetes workload whose containers are a `dynamic` block or an expression places one container
  named for the resource, its image `unresolved:dynamic container` (`containers` for Cloud Run) or
  `unresolved:container`; a `dynamic` block beside plain ones adds a second, `<name>.dynamic`. An
  ECS task definition with no `container_definitions` places one container, its image
  `unresolved:container_definitions`. A resource with an empty body (`resource "aws_s3_bucket" "b" {}`)
  is placed or listed as unmapped like any other. A `.tf.json` block type or label written as an
  array of objects (`"resource": [{...}]`) reads like the object form.
- **Only `./` and `../` sources are local.** The reader treats only those module sources as
  local. Pointer: when checking how a local module path is written, fetch
  [module block § Local paths](https://developer.hashicorp.com/terraform/language/block/module#local-paths)
  live.
- **Auto-loaded tfvars rank below the environment's file.** The reader ranks the environment's
  `<env>.tfvars` above the auto-loaded tfvars files, and a variable `default` lowest. Pointer:
  when checking Terraform's precedence, fetch
  [input variables § Assign values to variables](https://developer.hashicorp.com/terraform/language/values/variables#assign-values-to-variables)
  live.
- **A `.tf.json` block may be an array of objects at any level.** The reader takes each label
  level of a block (a resource's type and name) and its body as either a JSON object or a JSON
  array of objects, so `"resource": [{"aws_s3_bucket": {"b": {}}}]` places the same resource as the
  object form. Pointer: when checking where an array may stand in for an object, fetch
  [HCL JSON syntax § Blocks](https://github.com/hashicorp/hcl/blob/main/json/spec.md#blocks) live.
- **One task definition, several services.** Each service that runs a shared task definition places
  the task definition's containers on its own cluster with its own desired count, named
  `<container>@<service>`. The `@` separates the two parts, and a label prints it as `(at)`, like
  any other. **Pointer**: when deciding whether the cluster and the count belong to the service, or
  whether `@` can appear in a container or service name, fetch
  [task definitions](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/task_definitions.html),
  [services](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/ecs_services.html),
  [`name`](https://docs.aws.amazon.com/AmazonECS/latest/APIReference/API_ContainerDefinition.html#ECS-Type-ContainerDefinition-name)
  and [`serviceName`](https://docs.aws.amazon.com/AmazonECS/latest/APIReference/API_CreateService.html#ECS-CreateService-request-serviceName)
  live.
- **Helm reached through IaC is still Helm.** The collector declines Helm when a Terraform file
  declares a `helm_release` resource or a Pulumi program a `kubernetes:helm.sh` type, which refuses
  the whole record as `partial-read`, because the chart's workloads are not read. Pointer: when
  checking either type name, fetch the Terraform Helm provider's
  [`helm_release`](https://raw.githubusercontent.com/hashicorp/terraform-provider-helm/main/docs/resources/release.md)
  and the Pulumi Kubernetes provider's
  [`helm.sh/v3.Release`](https://www.pulumi.com/registry/packages/kubernetes/api-docs/helm/v3/release/)
  pages live. `kubernetes_manifest`
  and the `kubernetes_*` types the Terraform reader does not map appear under `## Unmapped
  resources`, since the Kubernetes tool itself is a shipped reader.
