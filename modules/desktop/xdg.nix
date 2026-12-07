{ ... }:
{
  flake.homeModules.xdg =
{ ... }:
{
  xdg = {
    mimeApps = {
        enable = true;
        defaultApplications = {
            "x-scheme-handler/http" = "zen-beta.desktop";
            "x-scheme-handler/https" = "zen-beta.desktop";
            "x-scheme-handler/about" = "zen-beta.desktop";
            "x-scheme-handler/unknown" = "zen-beta.desktop";
            "text/html" = "zen-beta.desktop";

            "application/pdf" = "org.pwmt.zathura-pdf-mupdf.desktop";

            "inode/directory" = "pcmanfm.desktop";
        };
    };
  };
}
  ;
}
