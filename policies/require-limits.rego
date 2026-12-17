package delivery.platform.require_limits

# Containers must have both resource requests and limits defined
# This policy ensures all containers specify CPU and memory requests/limits

deny[msg] {
  input.kind == "Deployment"
  container := input.spec.template.spec.containers[_]
  not container.resources.requests.cpu
  msg := sprintf("Container %q in Deployment %q must have CPU request defined", [container.name, input.metadata.name])
}

deny[msg] {
  input.kind == "Deployment"
  container := input.spec.template.spec.containers[_]
  not container.resources.requests.memory
  msg := sprintf("Container %q in Deployment %q must have memory request defined", [container.name, input.metadata.name])
}

deny[msg] {
  input.kind == "Deployment"
  container := input.spec.template.spec.containers[_]
  not container.resources.limits.cpu
  msg := sprintf("Container %q in Deployment %q must have CPU limit defined", [container.name, input.metadata.name])
}

deny[msg] {
  input.kind == "Deployment"
  container := input.spec.template.spec.containers[_]
  not container.resources.limits.memory
  msg := sprintf("Container %q in Deployment %q must have memory limit defined", [container.name, input.metadata.name])
}

# Also check StatefulSets
deny[msg] {
  input.kind == "StatefulSet"
  container := input.spec.template.spec.containers[_]
  not container.resources.requests.cpu
  msg := sprintf("Container %q in StatefulSet %q must have CPU request defined", [container.name, input.metadata.name])
}

deny[msg] {
  input.kind == "StatefulSet"
  container := input.spec.template.spec.containers[_]
  not container.resources.requests.memory
  msg := sprintf("Container %q in StatefulSet %q must have memory request defined", [container.name, input.metadata.name])
}

deny[msg] {
  input.kind == "StatefulSet"
  container := input.spec.template.spec.containers[_]
  not container.resources.limits.cpu
  msg := sprintf("Container %q in StatefulSet %q must have CPU limit defined", [container.name, input.metadata.name])
}

deny[msg] {
  input.kind == "StatefulSet"
  container := input.spec.template.spec.containers[_]
  not container.resources.limits.memory
  msg := sprintf("Container %q in StatefulSet %q must have memory limit defined", [container.name, input.metadata.name])
}

# Check DaemonSets
deny[msg] {
  input.kind == "DaemonSet"
  container := input.spec.template.spec.containers[_]
  not container.resources.requests.cpu
  msg := sprintf("Container %q in DaemonSet %q must have CPU request defined", [container.name, input.metadata.name])
}

deny[msg] {
  input.kind == "DaemonSet"
  container := input.spec.template.spec.containers[_]
  not container.resources.requests.memory
  msg := sprintf("Container %q in DaemonSet %q must have memory request defined", [container.name, input.metadata.name])
}

deny[msg] {
  input.kind == "DaemonSet"
  container := input.spec.template.spec.containers[_]
  not container.resources.limits.cpu
  msg := sprintf("Container %q in DaemonSet %q must have CPU limit defined", [container.name, input.metadata.name])
}

deny[msg] {
  input.kind == "DaemonSet"
  container := input.spec.template.spec.containers[_]
  not container.resources.limits.memory
  msg := sprintf("Container %q in DaemonSet %q must have memory limit defined", [container.name, input.metadata.name])
}

# Check initContainers in Deployments
deny[msg] {
  input.kind == "Deployment"
  container := input.spec.template.spec.initContainers[_]
  not container.resources.requests.cpu
  msg := sprintf("InitContainer %q in Deployment %q must have CPU request defined", [container.name, input.metadata.name])
}

deny[msg] {
  input.kind == "Deployment"
  container := input.spec.template.spec.initContainers[_]
  not container.resources.requests.memory
  msg := sprintf("InitContainer %q in Deployment %q must have memory request defined", [container.name, input.metadata.name])
}

deny[msg] {
  input.kind == "Deployment"
  container := input.spec.template.spec.initContainers[_]
  not container.resources.limits.cpu
  msg := sprintf("InitContainer %q in Deployment %q must have CPU limit defined", [container.name, input.metadata.name])
}

deny[msg] {
  input.kind == "Deployment"
  container := input.spec.template.spec.initContainers[_]
  not container.resources.limits.memory
  msg := sprintf("InitContainer %q in Deployment %q must have memory limit defined", [container.name, input.metadata.name])
}

# Check CronJobs
deny[msg] {
  input.kind == "CronJob"
  container := input.spec.jobTemplate.spec.template.spec.containers[_]
  not container.resources.requests.cpu
  msg := sprintf("Container %q in CronJob %q must have CPU request defined", [container.name, input.metadata.name])
}

deny[msg] {
  input.kind == "CronJob"
  container := input.spec.jobTemplate.spec.template.spec.containers[_]
  not container.resources.requests.memory
  msg := sprintf("Container %q in CronJob %q must have memory request defined", [container.name, input.metadata.name])
}

deny[msg] {
  input.kind == "CronJob"
  container := input.spec.jobTemplate.spec.template.spec.containers[_]
  not container.resources.limits.cpu
  msg := sprintf("Container %q in CronJob %q must have CPU limit defined", [container.name, input.metadata.name])
}

deny[msg] {
  input.kind == "CronJob"
  container := input.spec.jobTemplate.spec.template.spec.containers[_]
  not container.resources.limits.memory
  msg := sprintf("Container %q in CronJob %q must have memory limit defined", [container.name, input.metadata.name])
}