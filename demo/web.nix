# web: the shop's storefront. It asks for `postgres`, which Kix resolves to
# the `db` instance in the same namespace (cnpg-cluster answers to the alias
# `postgres`), and reads the database's address from it.
{
  scope,
  lib,
  kix,
  availability,
}:

let
  name = scope.instanceName;
  release = "1.30.6";
in
{
  meta = {
    version = "1.0.0";
    description = "Shop storefront";
    owner = "shop-team";
  };

  options = {
    image = kix.options.image {
      repository = "docker.io/nginxinc/nginx-unprivileged";
      tag = "${release}-alpine";
      digest = "sha256:f5116ed4606f3eb015dd4a8e28cb9b351476dc0ad4bc6e9f93b19cec130cdf03";
    };
    replicas = lib.mkOption {
      type = lib.types.ints.positive;
      default = kix.availability.pick availability {
        none = 1;
        pod = 2;
        node = 2;
        zone = 2;
      };
      description = "Number of storefront replicas.";
    };
    banner = lib.mkOption {
      type = lib.types.str;
      default = "Welcome";
      description = "Text the storefront shows on its front page.";
    };
  };

  build =
    {
      self,
      config,
      postgres,
      ...
    }:
    {
      configmap = scope.mkResource {
        apiVersion = "v1";
        kind = "ConfigMap";
        inherit name;
        data = {
          "index.html" = "<h1>${config.banner}</h1>\n";
          "default.conf" = ''
            server {
                listen 8080;
                location / {
                    root /etc/nginx/conf.d;
                    index index.html;
                }
                location /healthz {
                    default_type text/plain;
                    return 200 'ok\n';
                }
            }
          '';
        };
      };

      deployment =
        {
          inherit name;
          spec = {
            replicas = config.replicas;
            selector.matchLabels = scope.selectorLabels;
            template.metadata.annotations."checksum/config" = self.configmap.out.contentHash;
            template.spec = {
              terminationGracePeriodSeconds = 30;
              containers = [
                {
                  name = "web";
                  image = kix.image.ref config.image;
                  imagePullPolicy = config.image.pullPolicy;
                  env = kix.mkEnvVars {
                    DB_HOST = postgres.out.fqdn;
                    DB_PORT = toString postgres.out.port;
                  };
                  securityContext = {
                    runAsNonRoot = true;
                    readOnlyRootFilesystem = true;
                    allowPrivilegeEscalation = false;
                    capabilities.drop = [ "ALL" ];
                    seccompProfile.type = "RuntimeDefault";
                  };
                  ports = [ (kix.port "http" 8080) ];
                  livenessProbe = {
                    httpGet = {
                      path = "/healthz";
                      port = 8080;
                    };
                    periodSeconds = 10;
                  };
                  readinessProbe = {
                    httpGet = {
                      path = "/healthz";
                      port = 8080;
                    };
                    periodSeconds = 5;
                  };
                  volumeMounts = [
                    {
                      name = "config";
                      mountPath = "/etc/nginx/conf.d";
                      readOnly = true;
                    }
                    {
                      name = "tmp";
                      mountPath = "/tmp";
                    }
                  ];
                  resources = {
                    requests = {
                      cpu = "50m";
                      memory = "32Mi";
                    };
                    limits = {
                      cpu = "100m";
                      memory = "64Mi";
                    };
                  };
                }
              ];
              volumes = [
                {
                  name = "config";
                  configMap.name = self.configmap.out.name;
                }
                {
                  name = "tmp";
                  emptyDir = { };
                }
              ];
            };
          };
        }
        |> scope.mkDeployment;

      service =
        self.deployment
        |> kix.service.fromWorkload {
          inherit name;
          ports = [
            {
              name = "http";
              port = 80;
              targetPort = 8080;
              protocol = "TCP";
            }
          ];
        }
        |> scope.mkResource;

      root.resource = self.service;
    };
}
