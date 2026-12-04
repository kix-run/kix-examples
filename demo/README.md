# The shop demo

The cluster from the demo video on [kix.run](https://kix.run/). It has a
Postgres database called `db`, run by CloudNativePG, and a storefront called
`web` that asks for `postgres` and reads the database's address from it.

The files are the ones the video shows, so you can run every step of it
yourself.

| File | Lines | What it holds |
| --- | --- | --- |
| [`cluster.nix`](./cluster.nix) | 22 | The `shop` cluster: the Postgres operator, the database, and the web app |
| [`network.nix`](./network.nix) | 15 | Tells Kix the cluster runs Cilium, and turns on network policy generation |
| [`web.nix`](./web.nix) | 170 | The web app's package: a ConfigMap, a Deployment, and a Service |
| [`kind-config.yaml`](./kind-config.yaml) | 7 | A kind cluster without its default CNI, for Cilium |

The root [`flake.nix`](../flake.nix) registers the cluster under the name
`shop`. In the video the project has its own 16-line `flake.nix`, which is why
the video counts four files and 225 lines.

## Prerequisites

- Kix. See [Install and run Kix](https://kix.run/docs/how-to/start-and-inspect/install-and-run-the-kix-cli/).
- Docker, Colima, or OrbStack running, with
  [kind](https://kind.sigs.k8s.io/docs/user/quick-start/#installation) and
  `kubectl`.
- The [Cilium CLI](https://docs.cilium.io/en/stable/gettingstarted/k8s-install-default/#install-the-cilium-cli),
  to install Cilium on the kind cluster.

The first three steps below need only Kix. They compile the cluster on your
machine and never contact Kubernetes.

## Check, break, and fix

Run these from the repo root.

```sh
kix check shop
```

The check compiles the whole cluster and passes.

Now move the database into a namespace of its own. In `cluster.nix`, take
`db.package` out of `instances.shop` and declare it under `data`:

```nix
instances.data.db.package = packages.cnpg-cluster;

instances.shop = {
  web = {
    package = import ./web.nix;
    config.banner = "Welcome to the shop";
  };
};
```

```sh
kix check shop
```

The check fails. `web` asks for `postgres`, the `shop` namespace no longer has
one, and Kix found a match in `data`, so it prints the line to add:

```text
shop/web: dependency 'postgres' has no instance in namespace 'shop', and 1 instance in another namespace matches: data/db.
Fix: To use data/db, add this line to instances.shop.web:
  deps.postgres = ref.data.db;
```

Add that line to `web`:

```nix
web = {
  package = import ./web.nix;
  deps.postgres = ref.data.db;   # use the database in the data namespace
  config.banner = "Welcome to the shop";
};
```

`kix check shop` passes again.

## See the graph

```sh
kix graph shop
```

Kix prints every resource and what it waits for: 61 resources and 139
dependencies. `web` reads the database's address, so the database has to be
ready first, and the database needs its operator before that.

## Deploy

Create a kind cluster and install Cilium on it:

```sh
kind create cluster --config demo/kind-config.yaml
cilium install --wait
```

Cilium is installed outside Kix here. `network.nix` tells Kix that the cluster
already has it, and Kix writes a `CiliumNetworkPolicy` for every connection
between the instances.

```sh
kix deploy shop -y
```

Kix starts the Postgres operator and waits until it is ready, then the
database, then the web app. The first deploy takes about a minute.

```sh
kubectl get ciliumnetworkpolicies -A
```

Every namespace starts with all traffic denied. `web` may reach the database,
because it reads the database's address.

## Change one value

Change the banner in `cluster.nix`:

```nix
config.banner = "Hello from the shop";
```

```sh
kix plan shop --read-only
kix deploy shop -y
kix status shop
```

The plan shows one changed line in the web app's ConfigMap, and that the web
app restarts to pick it up. The deploy applies only that change.

## Clean up

```sh
kind delete cluster --name kix-shop
```
