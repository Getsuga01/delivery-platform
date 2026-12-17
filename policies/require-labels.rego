package delivery.platform.require_labels

# Resources must have required Kubernetes labels
# Required labels: app.kubernetes.io/name, app.kubernetes.io/version

required_labels := {
  "app.kubernetes.io/name",
  "app.kubernetes.io/version",
}

# Check Deployments
deny[msg] {
  input.kind == "Deployment"
  missing := required_labels - object.keys(input.metadata.labels)
  count(missing) > 0
  msg := sprintf("Deployment %q is missing required labels: %v", [input.metadata.name, missing])
}

# Check StatefulSets
deny[msg] {
  input.kind == "StatefulSet"
  missing := required_labels - object.keys(input.metadata.labels)
  count(missing) > 0
  msg := sprintf("StatefulSet %q is missing required labels: %v", [input.metadata.name, missing])
}

# Check DaemonSets
deny[msg] {
  input.kind == "DaemonSet"
  missing := required_labels - object.keys(input.metadata.labels)
  count(missing) > 0
  msg := sprintf("DaemonSet %q is missing required labels: %v", [input.metadata.name, missing])
}

# Check CronJobs
deny[msg] {
  input.kind == "CronJob"
  missing := required_labels - object.keys(input.metadata.labels)
  count(missing) > 0
  msg := sprintf("CronJob %q is missing required labels: %v", [input.metadata.name, missing])
}

# Check Services
deny[msg] {
  input.kind == "Service"
  missing := required_labels - object.keys(input.metadata.labels)
  count(missing) > 0
  msg := sprintf("Service %q is missing required labels: %v", [input.metadata.name, missing])
}

# Check Ingresses
deny[msg] {
  input.kind == "Ingress"
  missing := required_labels - object.keys(input.metadata.labels)
  count(missing) > 0
  msg := sprintf("Ingress %q is missing required labels: %v", [input.metadata.name, missing])
}

# Check ConfigMaps
deny[msg] {
  input.kind == "ConfigMap"
  missing := required_labels - object.keys(input.metadata.labels)
  count(missing) > 0
  msg := sprintf("ConfigMap %q is missing required labels: %v", [input.metadata.name, missing])
}

# Check Secrets
deny[msg] {
  input.kind == "Secret"
  missing := required_labels - object.keys(input.metadata.labels)
  count(missing) > 0
  msg := sprintf("Secret %q is missing required labels: %v", [input.metadata.name, missing])
}

# Check Pod template labels (for Deployments, StatefulSets, DaemonSets, CronJobs)
deny[msg] {
  input.kind == "Deployment"
  missing := required_labels - object.keys(input.spec.template.metadata.labels)
  count(missing) > 0
  msg := sprintf("Deployment %q pod template is missing required labels: %v", [input.metadata.name, missing])
}

deny[msg] {
  input.kind == "StatefulSet"
  missing := required_labels - object.keys(input.spec.template.metadata.labels)
  count(missing) > 0
  msg := sprintf("StatefulSet %q pod template is missing required labels: %v", [input.metadata.name, missing])
}

deny[msg] {
  input.kind == "DaemonSet"
  missing := required_labels - object.keys(input.spec.template.metadata.labels)
  count(missing) > 0
  msg := sprintf("DaemonSet %q pod template is missing required labels: %v", [input.metadata.name, missing])
}

deny[msg] {
  input.kind == "CronJob"
  missing := required_labels - object.keys(input.spec.jobTemplate.spec.template.metadata.labels)
  count(missing) > 0
  msg := sprintf("CronJob %q pod template is missing required labels: %v", [input.metadata.name, missing])
}

# Check Jobs
deny[msg] {
  input.kind == "Job"
  missing := required_labels - object.keys(input.metadata.labels)
  count(missing) > 0
  msg := sprintf("Job %q is missing required labels: %v", [input.metadata.name, missing])
}

deny[msg] {
  input.kind == "Job"
  missing := required_labels - object.keys(input.spec.template.metadata.labels)
  count(missing) > 0
  msg := sprintf("Job %q pod template is missing required labels: %v", [input.metadata.name, missing])
}

# Check PodDisruptionBudgets
deny[msg] {
  input.kind == "PodDisruptionBudget"
  missing := required_labels - object.keys(input.metadata.labels)
  count(missing) > 0
  msg := sprintf("PodDisruptionBudget %q is missing required labels: %v", [input.metadata.name, missing])
}

# Check HorizontalPodAutoscalers
deny[msg] {
  input.kind == "HorizontalPodAutoscaler"
  missing := required_labels - object.keys(input.metadata.labels)
  count(missing) > 0
  msg := sprintf("HorizontalPodAutoscaler %q is missing required labels: %v", [input.metadata.name, missing])
}