# web: the shop's storefront. It asks for `postgres`, which Kix resolves to
# the `db` instance in the same namespace, and reads the database's address
# from it.
{
  scope,
  lib,
  kix,
  ...
}:

let
  name = scope.instanceName;
  health = {
    path = "/health";
    port = 5678;
  };
in
{
  meta = {
    version = "1.0.0";
    description = "Shop storefront";
    owner = "shop-team";
  };

  options = {
    image = kix.options.image {
      repository = "docker.io/hashicorp/http-echo";
      tag = "1.0.0";
      digest = "sha256:fcb75f691c8b0414d670ae570240cbf95502cc18a9ba57e982ecac589760a186";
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
      deployment =
        {
          inherit name;
          spec.selector.matchLabels = scope.selectorLabels;
          spec.template.spec.terminationGracePeriodSeconds = 30;
          spec.template.spec.containers = [
            {
              name = "web";
              image = kix.image.ref config.image;
              env = kix.mkEnvVars {
                ECHO_TEXT = config.banner;
                DB_HOST = postgres.out.fqdn;
                DB_PORT = toString postgres.out.port;
              };
              ports = [ (kix.port "http" 5678) ];
              readinessProbe.httpGet = health;
              livenessProbe.httpGet = health;
              resources.requests.cpu = "10m";
              resources.requests.memory = "16Mi";
              resources.limits.cpu = "100m";
              resources.limits.memory = "32Mi";
              securityContext = {
                runAsNonRoot = true;
                readOnlyRootFilesystem = true;
                allowPrivilegeEscalation = false;
                capabilities.drop = [ "ALL" ];
                seccompProfile.type = "RuntimeDefault";
              };
            }
          ];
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
              targetPort = 5678;
            }
          ];
        }
        |> scope.mkResource;

      root.resource = self.service;
    };
}
