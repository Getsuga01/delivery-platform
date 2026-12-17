package delivery.platform.deny_latest_tag

# Container images must not use 'latest' tag or have no tag
# This policy prevents accidental deployment of uncontrolled image versions

deny[msg] {
  input.kind == "Deployment"
  container := input.spec.template.spec.containers[_]
  image := container.image
  is_latest_or_untagged(image)
  msg := sprintf("Container %q in Deployment %q uses 'latest' tag or no tag: %q", [container.name, input.metadata.name, image])
}

deny[msg] {
  input.kind == "Deployment"
  container := input.spec.template.spec.initContainers[_]
  image := container.image
  is_latest_or_untagged(image)
  msg := sprintf("InitContainer %q in Deployment %q uses 'latest' tag or no tag: %q", [container.name, input.metadata.name, image])
}

deny[msg] {
  input.kind == "StatefulSet"
  container := input.spec.template.spec.containers[_]
  image := container.image
  is_latest_or_untagged(image)
  msg := sprintf("Container %q in StatefulSet %q uses 'latest' tag or no tag: %q", [container.name, input.metadata.name, image])
}

deny[msg] {
  input.kind == "StatefulSet"
  container := input.spec.template.spec.initContainers[_]
  image := container.image
  is_latest_or_untagged(image)
  msg := sprintf("InitContainer %q in StatefulSet %q uses 'latest' tag or no tag: %q", [container.name, input.metadata.name, image])
}

deny[msg] {
  input.kind == "DaemonSet"
  container := input.spec.template.spec.containers[_]
  image := container.image
  is_latest_or_untagged(image)
  msg := sprintf("Container %q in DaemonSet %q uses 'latest' tag or no tag: %q", [container.name, input.metadata.name, image])
}

deny[msg] {
  input.kind == "DaemonSet"
  container := input.spec.template.spec.initContainers[_]
  image := container.image
  is_latest_or_untagged(image)
  msg := sprintf("InitContainer %q in DaemonSet %q uses 'latest' tag or no tag: %q", [container.name, input.metadata.name, image])
}

deny[msg] {
  input.kind == "CronJob"
  container := input.spec.jobTemplate.spec.template.spec.containers[_]
  image := container.image
  is_latest_or_untagged(image)
  msg := sprintf("Container %q in CronJob %q uses 'latest' tag or no tag: %q", [container.name, input.metadata.name, image])
}

deny[msg] {
  input.kind == "CronJob"
  container := input.spec.jobTemplate.spec.template.spec.initContainers[_]
  image := container.image
  is_latest_or_untagged(image)
  msg := sprintf("InitContainer %q in CronJob %q uses 'latest' tag or no tag: %q", [container.name, input.metadata.name, image])
}

deny[msg] {
  input.kind == "Job"
  container := input.spec.template.spec.containers[_]
  image := container.image
  is_latest_or_untagged(image)
  msg := sprintf("Container %q in Job %q uses 'latest' tag or no tag: %q", [container.name, input.metadata.name, image])
}

deny[msg] {
  input.kind == "Job"
  container := input.spec.template.spec.initContainers[_]
  image := container.image
  is_latest_or_untagged(image)
  msg := sprintf("InitContainer %q in Job %q uses 'latest' tag or no tag: %q", [container.name, input.metadata.name, image])
}

deny[msg] {
  input.kind == "Pod"
  container := input.spec.containers[_]
  image := container.image
  is_latest_or_untagged(image)
  msg := sprintf("Container %q in Pod %q uses 'latest' tag or no tag: %q", [container.name, input.metadata.name, image])
}

deny[msg] {
  input.kind == "Pod"
  container := input.spec.initContainers[_]
  image := container.image
  is_latest_or_untagged(image)
  msg := sprintf("InitContainer %q in Pod %q uses 'latest' tag or no tag: %q", [container.name, input.metadata.name, image])
}

# Helper function to check if image uses 'latest' tag or has no tag
is_latest_or_untagged(image) {
  # Check if image ends with ':latest' or has no tag (no colon after last slash)
  endswith(image, ":latest")
}

is_latest_or_untagged(image) {
  # Check if image has no tag (no colon after the last slash)
  # This regex matches images without a tag: repository or repository/
  not contains(image, ":")
  not endswith(image, "@")
}

# Also reject images with digest-only references (no tag) in some contexts
# but allow digest references since they are immutable
# The above logic allows digest references (contains @) but rejects untagged images