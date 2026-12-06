# Argo CD Image Updater --- Private Docker Hub Lab

A hands-on lab demonstrating how **Argo CD Image Updater** detects a
newer image in a private Docker Hub repository, commits the image change
back to GitHub, and lets Argo CD deploy the new image to Kubernetes.

This README records the working setup, important configuration,
commands, troubleshooting notes, and the end-to-end workflow so the lab
can be reused as a reference in future projects.

------------------------------------------------------------------------

## 1. Lab outcome

The lab successfully implemented this automated flow:

``` text
Build and push a new image tag to private Docker Hub
                    |
                    v
        Argo CD Image Updater
        - authenticates to Docker Hub
        - checks eligible image tags
        - selects the newer semver tag
                    |
                    v
          Git write-back to GitHub
          - updates Kustomize image
          - creates a Git commit
          - pushes to main
                    |
                    v
                 Argo CD
          - detects the Git change
          - synchronizes the application
                    |
                    v
               Kubernetes
          - performs a rolling update
          - starts a Pod with the new image
```

**Final verified result:** the Pod in namespace `image-updater-demo` was
Running and Healthy with:

``` text
rizwanuddindev/argocd-image-updater-lab:1.1
```

The lab demonstrated private registry authentication, semver-based tag
selection, Git write-back, Argo CD synchronization, and Kubernetes
rollout.

------------------------------------------------------------------------

## 2. Environment

  Component                  Lab configuration
  -------------------------- ---------------------------------------------
  Operating system / shell   Windows, PowerShell
  Local Kubernetes           Minikube
  Kubernetes context         `argocd`
  Argo CD namespace          `argocd`
  Argo CD version            `v3.6.4`
  Argo CD Image Updater      `v1.5.1+26b243c`
  Image Updater API          `argocd-image-updater.argoproj.io/v1alpha1`
  Image Updater resource     `ImageUpdater`
  Argo CD Application        `image-updater-demo`
  Application namespace      `image-updater-demo`
  Git branch                 `main`
  Image registry             Docker Hub
  Image repository           `rizwanuddindev/argocd-image-updater-lab`

> The lab uses the CRD-based `ImageUpdater` resource. Do not copy older
> annotation-only examples without adapting them to the installed Image
> Updater version.

------------------------------------------------------------------------

## 3. Repositories and local folders

### GitHub repository

``` text
https://github.com/Rizwan-Ksa/argocd-image-updater-lab
```

SSH URL used for Git write-back:

``` text
git@github.com:Rizwan-Ksa/argocd-image-updater-lab.git
```

Local working directory:

``` text
C:\Data\devops\argocd\argocd-image-updater-lab
```

### Docker Hub repository

Private image repository:

``` text
rizwanuddindev/argocd-image-updater-lab
```

Docker Hub repository page:

``` text
https://hub.docker.com/repository/docker/rizwanuddindev/argocd-image-updater-lab/general
```

Tags page:

``` text
https://hub.docker.com/repository/docker/rizwanuddindev/argocd-image-updater-lab/tags
```

The lab built and pushed tags `1.0` and `1.1`.

------------------------------------------------------------------------

## 4. Repository structure

The relevant repository layout:

``` text
argocd-image-updater-lab/
├── my-app-base/
│   ├── deployment.yaml
│   └── kustomization.yaml
├── environments/
│   └── dev/
│       └── my-app/
│           ├── namespace.yaml
│           └── kustomization.yaml
├── private-image/
│   └── Dockerfile
├── application.yaml
└── image-updater.yaml
```

### What each folder/file does

  -----------------------------------------------------------------------
  Path                                Purpose
  ----------------------------------- -----------------------------------
  `private-image/Dockerfile`          Builds the custom Nginx image

  `my-app-base/deployment.yaml`       Kubernetes Deployment and image
                                      reference

  `my-app-base/kustomization.yaml`    Kustomize base resources

  `environments/dev/my-app/`          Development overlay and namespace

  `application.yaml`                  Argo CD Application definition

  `image-updater.yaml`                Image Updater CRD configuration
  -----------------------------------------------------------------------

The Argo CD Application source path is:

``` text
environments/dev/my-app
```

The Image Updater Git write-back target is:

``` text
kustomization:../../../my-app-base
```

This relative path is resolved from the Application source path and
points to `my-app-base`.

------------------------------------------------------------------------

## 5. Custom private Nginx image

The Dockerfile used for the custom image:

``` dockerfile
FROM nginx:1.27.5

RUN echo '<h1>My Private Nginx Image - Version 1.1</h1>' > /usr/share/nginx/html/index.html

EXPOSE 80
```

Build and push from the repository root in PowerShell:

``` powershell
docker build -t rizwanuddindev/argocd-image-updater-lab:1.1 .\private-image
docker push rizwanuddindev/argocd-image-updater-lab:1.1
```

For the initial `1.0` image, use the `1.0` tag and corresponding page
content.

To inspect local images:

``` powershell
docker images
```

To inspect repository tags, use the Docker Hub Tags page linked above.

> For a future release, update the page content or application code,
> build a new tag, and push it to Docker Hub. Do not overwrite an
> existing tag if you want a clear, reproducible version history.

------------------------------------------------------------------------

## 6. Kubernetes Deployment

The base Deployment uses the private Docker Hub image and a Kubernetes
pull secret:

``` yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: nginx
spec:
  replicas: 1
  selector:
    matchLabels:
      app: nginx
  template:
    metadata:
      labels:
        app: nginx
    spec:
      imagePullSecrets:
        - name: dockerhub-secret
      containers:
        - name: nginx
          image: rizwanuddindev/argocd-image-updater-lab:1.0
          ports:
            - containerPort: 80
```

At the end of the lab, Git was automatically updated to tag `1.1`, and
Argo CD deployed that version.

### Important: Kubernetes pull secret namespace

The workload runs in namespace `image-updater-demo`. Its image pull
secret must exist in the **same namespace**:

``` text
Secret:    dockerhub-secret
Namespace: image-updater-demo
```

This secret allows the Kubernetes kubelet to pull the private image when
starting the Pod.

------------------------------------------------------------------------

## 7. Two separate Docker Hub authentication uses

A key lesson from this lab is that there are two separate consumers of
Docker Hub credentials.

  -----------------------------------------------------------------------
  Secret                  Namespace               Used by
  ----------------------- ----------------------- -----------------------
  `dockerhub-secret`      `image-updater-demo`    Kubernetes workload /
                                                  kubelet pulls the
                                                  private image

  `dockerhub-secret`      `argocd`                Argo CD Image Updater
                                                  reads registry
                                                  credentials to inspect
                                                  tags
  -----------------------------------------------------------------------

The Image Updater configuration references the second secret:

``` yaml
pullSecret: pullsecret:argocd/dockerhub-secret
```

**Do not assume one Kubernetes Secret can be referenced across
namespaces.** The Image Updater secret and workload pull secret are
separate resources in their respective namespaces.

### Create or update the Image Updater registry secret

Use a Docker Hub Personal Access Token (PAT) with the permissions needed
to read the private repository. Do not put the token in Git or README
files.

In PowerShell, enter the token securely:

``` powershell
$secureToken = Read-Host "Enter Docker Hub PAT" -AsSecureString
$token = [System.Net.NetworkCredential]::new("", $secureToken).Password
```

Create/update the secret in the `argocd` namespace:

``` powershell
kubectl create secret docker-registry dockerhub-secret `
  --namespace argocd `
  --docker-server=https://registry-1.docker.io `
  --docker-username=YOUR_DOCKERHUB_USERNAME `
  --docker-password="$token" `
  --dry-run=client -o yaml | kubectl apply -f -
```

Clear the token from PowerShell variables when finished:

``` powershell
$token = $null
$secureToken = $null
```

Verify the Secret metadata without printing its credentials:

``` powershell
kubectl get secret dockerhub-secret -n argocd
```

Expected type:

``` text
kubernetes.io/dockerconfigjson
```

**Important registry endpoint:** use exactly:

``` text
https://registry-1.docker.io
```

A typo in this endpoint, or a different registry key in the Docker
config JSON, can cause Image Updater to report that no matching auth
entry exists.

The existing workload secret in `image-updater-demo` should remain in
place while the Pod needs to pull the private image. If it ever needs to
be recreated, create it in that namespace too, using the same correct
registry endpoint and a suitable read token.

------------------------------------------------------------------------

## 8. Image Updater configuration

The working `image-updater.yaml` configuration:

``` yaml
apiVersion: argocd-image-updater.argoproj.io/v1alpha1
kind: ImageUpdater
metadata:
  name: nginx-image-updater
  namespace: argocd
spec:
  writeBackConfig:
    method: "git:secret:image-updater-git-ssh"
    gitConfig:
      repository: "git@github.com:Rizwan-Ksa/argocd-image-updater-lab.git"
      branch: "main"
      writeBackTarget: "kustomization:../../../my-app-base"
  applicationRefs:
    - namePattern: "image-updater-demo"
      images:
        - alias: nginx
          imageName: rizwanuddindev/argocd-image-updater-lab:1.x
          commonUpdateSettings:
            updateStrategy: semver
            pullSecret: pullsecret:argocd/dockerhub-secret
```

Apply or update it from the repository folder:

``` powershell
kubectl apply -f .\image-updater.yaml
```

Inspect it:

``` powershell
kubectl describe imageupdater nginx-image-updater -n argocd
```

### Understand the important fields

  -----------------------------------------------------------------------
  Field                               Meaning
  ----------------------------------- -----------------------------------
  `apiVersion` / `kind`               Uses the installed Image Updater
                                      CRD

  `metadata.namespace`                ImageUpdater resource is in
                                      `argocd`

  `namePattern`                       Selects the Argo CD Application
                                      named `image-updater-demo`

  `alias`                             Local alias for this managed image,
                                      here `nginx`

  `imageName`                         Image repository and allowed tag
                                      pattern

  `updateStrategy: semver`            Selects the highest eligible
                                      semantic version

  `pullSecret`                        Tells Image Updater where to read
                                      Docker Hub credentials

  `method: git:secret:...`            Uses an SSH credential Secret for
                                      Git write-back

  `repository`                        Git repository to clone and update

  `branch`                            Branch receiving the automated
                                      commit

  `writeBackTarget`                   Kustomize file/location to update
  -----------------------------------------------------------------------

### Why `1.x` matters

The configured image constraint is:

``` yaml
imageName: rizwanuddindev/argocd-image-updater-lab:1.x
```

This limits eligible versions to the `1.x` major-version line. With the
`semver` strategy, Image Updater can select a newer eligible version
such as `1.1` rather than jumping to a different major version.

For production, carefully choose tag constraints and update policies. A
broad tag pattern can permit updates you did not intend.

------------------------------------------------------------------------

## 9. Git write-back authentication

Image Updater needs permission to push a commit to the GitHub
repository.

The configured reference is:

``` yaml
method: "git:secret:image-updater-git-ssh"
```

The Secret is in the `argocd` namespace and contains the SSH credential
used for Git write-back.

The repository is:

``` text
git@github.com:Rizwan-Ksa/argocd-image-updater-lab.git
```

The SSH deploy key must have write access to this repository.

**Security reminders:**

-   Never commit a private SSH key, Docker Hub PAT, or Kubernetes Secret
    manifest containing credentials.
-   Never paste tokens or private keys into chat, logs, screenshots, or
    source control.
-   Use dedicated credentials with the minimum permissions required.
-   Rotate credentials if they are accidentally exposed.
-   Keep the Git SSH credential separate from the Docker Hub registry
    credential.

------------------------------------------------------------------------

## 10. How to verify the complete workflow

### A. Check the ImageUpdater resource

``` powershell
kubectl get imageupdater -n argocd
kubectl describe imageupdater nginx-image-updater -n argocd
```

Look for:

-   `Applications Matched: 1`
-   `Images Managed: 1`
-   A recent successful reconciliation
-   A recent update showing the selected tag

A `Ready=True` condition alone is not sufficient proof of success. Read
the condition's `Reason` and `Message`, and check whether an
`Error=True` condition is also present.

### B. Inspect Image Updater controller logs

``` powershell
kubectl logs deployment/argocd-image-updater-controller -n argocd --since=10m
```

Filter useful messages in PowerShell:

``` powershell
kubectl logs deployment/argocd-image-updater-controller -n argocd --since=10m |
    Select-String -Pattern "registry-1.docker.io|argocd-image-updater-lab|error|updated|commit|push|1.1"
```

Successful update logs in this lab included messages similar to:

``` text
Setting new image to rizwanuddindev/argocd-image-updater-lab:1.1
```

``` text
Successfully updated image '...:1.0' to '...:1.1'
```

``` text
Committing 1 parameter update(s) for application image-updater-demo
```

``` text
git push origin main
```

``` text
Processing results: applications=1 images_considered=1 images_skipped=0 images_updated=1 errors=0
```

### C. Verify the GitHub commit

From the local repository folder:

``` powershell
git fetch origin
git log origin/main -5 --oneline
```

Inspect the Deployment file as it exists on the remote branch:

``` powershell
git show origin/main:my-app-base/deployment.yaml
```

Confirm it contains:

``` yaml
image: rizwanuddindev/argocd-image-updater-lab:1.1
```

If your local branch is behind, update it when appropriate:

``` powershell
git pull origin main
```

### D. Verify Argo CD and Kubernetes

``` powershell
kubectl get applications -n argocd
kubectl get pods -n image-updater-demo
kubectl get deployment nginx -n image-updater-demo
```

Check the image configured on the Deployment:

``` powershell
kubectl get deployment nginx -n image-updater-demo -o jsonpath="{.spec.template.spec.containers[0].image}"
```

Check the image used by the Pod:

``` powershell
kubectl get pods -n image-updater-demo -o jsonpath="{.items[0].spec.containers[0].image}"
```

Expected image:

``` text
rizwanuddindev/argocd-image-updater-lab:1.1
```

For more detail:

``` powershell
kubectl describe pod -n image-updater-demo <POD_NAME>
```

### E. Verify the application response

Start a port-forward:

``` powershell
kubectl port-forward deployment/nginx -n image-updater-demo 8081:80
```

Keep that PowerShell window open. In another PowerShell window:

``` powershell
(Invoke-WebRequest http://localhost:8081 -UseBasicParsing).Content
```

The page should show the content built into the current image, for
example:

``` html
<h1>My Private Nginx Image - Version 1.1</h1>
```

Stop port-forwarding with `Ctrl+C`.

------------------------------------------------------------------------

## 11. Troubleshooting notes from this lab

### Problem: `no valid auth entry for registry https://registry-1.docker.io found in image pull secret`

**Observed log:**

``` text
Could not fetch credentials: no valid auth entry for registry
https://registry-1.docker.io found in image pull secret
```

**Cause in this lab:** the Docker config Secret had been created with a
registry server value that did not match the endpoint Image Updater was
looking for. One command also contained the typo
`registory-1.docker.io`.

**Fix:** recreate/update the Image Updater Secret in namespace `argocd`
with this exact registry endpoint:

``` text
https://registry-1.docker.io
```

Then wait for another reconciliation and inspect fresh controller logs.

### Problem: Pod cannot pull the private image

Check the Pod events:

``` powershell
kubectl describe pod -n image-updater-demo <POD_NAME>
```

Check that the pull secret exists in the workload namespace:

``` powershell
kubectl get secret dockerhub-secret -n image-updater-demo
```

Check that the Deployment references it:

``` yaml
imagePullSecrets:
  - name: dockerhub-secret
```

Remember: the secret in namespace `argocd` is for Image Updater. The
secret in `image-updater-demo` is for the Kubernetes workload.

### Problem: Image Updater reports an error but `Ready=True`

Inspect all conditions:

``` powershell
kubectl describe imageupdater nginx-image-updater -n argocd
```

Do not interpret `Ready=True` by itself. For example, this combination
indicates reconciliation completed but encountered errors:

``` text
Error=True
Reason=PartialErrors

Ready=True
Reason=ReconcileCompletedWithErrors
```

Use the latest controller logs to identify the actual failure.

### Problem: Image Updater detects the image but Git is not updated

Check:

1.  The Git SSH Secret exists in namespace `argocd`.
2.  The deploy key has write access to the repository.
3.  The Git URL and branch are correct.
4.  The write-back target resolves to the intended Kustomize base.
5.  Controller logs show whether the commit and push succeeded.

Useful command:

``` powershell
kubectl logs deployment/argocd-image-updater-controller -n argocd --since=15m
```

### Problem: Git is updated but Kubernetes still runs the old image

Check the Argo CD Application:

``` powershell
kubectl get applications -n argocd
kubectl describe application image-updater-demo -n argocd
```

Then inspect the Deployment and Pods:

``` powershell
kubectl get deployment nginx -n image-updater-demo
kubectl get pods -n image-updater-demo
```

Confirm that automated sync is configured on the Argo CD Application and
that the Application is not blocked by a sync or health error.

------------------------------------------------------------------------

## 12. Useful day-to-day commands

Run these from PowerShell.

### Argo CD

``` powershell
kubectl get applications -n argocd
kubectl describe application image-updater-demo -n argocd
```

### Image Updater

``` powershell
kubectl get imageupdater -n argocd
kubectl describe imageupdater nginx-image-updater -n argocd
kubectl logs deployment/argocd-image-updater-controller -n argocd --since=10m
```

### Application workload

``` powershell
kubectl get all -n image-updater-demo
kubectl get pods -n image-updater-demo -o wide
kubectl describe deployment nginx -n image-updater-demo
```

### Git

``` powershell
git status -sb
git fetch origin
git log origin/main -5 --oneline
git show origin/main:my-app-base/deployment.yaml
```

### Docker

``` powershell
docker images
docker build -t rizwanuddindev/argocd-image-updater-lab:1.2 .\private-image
docker push rizwanuddindev/argocd-image-updater-lab:1.2
```

The `1.2` commands are an example of a future release. With the
configured `1.x` constraint and semver strategy, `1.2` should be
eligible for consideration after it is pushed.

------------------------------------------------------------------------

## 13. Important concepts to remember

### Image Updater and Argo CD have different responsibilities

-   **Argo CD Image Updater** checks image registries and updates the
    image reference in the configured write-back destination.
-   **Git** stores the desired image version in the repository.
-   **Argo CD** compares the Git desired state with the Kubernetes live
    state and synchronizes changes.
-   **Kubernetes Deployment** performs the rollout and creates
    replacement Pods.

Image Updater does not replace Argo CD. It automates the image-version
change that Argo CD then deploys.

### Git write-back versus direct Application write-back

This lab previously explored two approaches:

1.  **Direct Application write-back:** Image Updater updates the Argo CD
    Application's image parameters.
2.  **Git write-back:** Image Updater commits the updated image
    reference to Git.

This lab's final configuration uses **Git write-back**, so the Git
repository remains the recorded desired state for the image version.

### Two credentials, two purposes

-   Docker Hub PAT: lets Image Updater inspect private registry tags;
    Kubernetes also needs valid registry credentials to pull the image.
-   Git SSH deploy key: lets Image Updater push the manifest change to
    GitHub.

They are not interchangeable.

------------------------------------------------------------------------

## 14. Safe cleanup considerations

Do not delete the `argocd` namespace if it contains other Argo CD
applications or lab resources you still need.

Before deleting anything, inspect what exists:

``` powershell
kubectl get applications -n argocd
kubectl get imageupdater -n argocd
kubectl get pods -n image-updater-demo
kubectl get secrets -n argocd
kubectl get secrets -n image-updater-demo
```

If you later decide to remove only this lab, identify and remove only
its own Argo CD Application, ImageUpdater resource, namespace, and
dedicated credentials after confirming they are not shared by another
workload. Removing a Kubernetes Secret can break any workload or
controller that still references it.

------------------------------------------------------------------------

## 15. Suggested future exercises

Use this working lab as the starting point for further learning:

-   Push `1.2` and observe the complete automated update.
-   Experiment with tag filtering and `allowTags`.
-   Compare semver with other update strategies supported by your
    installed version.
-   Test what happens when the registry is temporarily unavailable.
-   Inspect reconciliation intervals and controller logs.
-   Test a deliberate Git write-back failure in a disposable branch or
    lab.
-   Learn how to monitor Image Updater in a production EKS environment.
-   Define separate image update policies for development, staging, and
    production.

For production, use protected branches, least-privilege credentials,
controlled promotion, and an explicit deployment approval strategy where
required. Do not automatically apply a development update policy to
production.

------------------------------------------------------------------------

## 16. Final verified state

At the completion of this lab:

-   [x] Argo CD is installed and working.
-   [x] Argo CD Image Updater CRD/controller is installed.
-   [x] Argo CD Application `image-updater-demo` is managed by Argo CD.
-   [x] A private Docker Hub image repository is used.
-   [x] Kubernetes can pull the private image using a namespace-local
    pull secret.
-   [x] Image Updater has its own Docker Hub registry credential in
    namespace `argocd`.
-   [x] Image Updater uses the `semver` strategy with the `1.x` image
    constraint.
-   [x] Git write-back uses an SSH Secret.
-   [x] Image Updater detected tag `1.1`.
-   [x] Image Updater committed and pushed the updated Kustomize image
    reference to GitHub.
-   [x] Argo CD synchronized the Git change.
-   [x] Kubernetes rolled out a new Pod using image `1.1`.
-   [x] The new Pod was Running, Ready, and Healthy.

**Final deployed image:**

``` text
rizwanuddindev/argocd-image-updater-lab:1.1
```

------------------------------------------------------------------------

## References

-   [Argo CD Image Updater
    documentation](https://argocd-image-updater.readthedocs.io/)
-   [Argo CD documentation](https://argo-cd.readthedocs.io/)
-   [Kubernetes documentation ---
    Images](https://kubernetes.io/docs/concepts/containers/images/)
-   [Kubernetes documentation ---
    Secrets](https://kubernetes.io/docs/concepts/configuration/secret/)
-   [Kustomize
    documentation](https://kubectl.docs.kubernetes.io/references/kustomize/)
-   [Lab GitHub
    repository](https://github.com/Rizwan-Ksa/argocd-image-updater-lab)
-   [Docker Hub private image
    repository](https://hub.docker.com/repository/docker/rizwanuddindev/argocd-image-updater-lab/general)
