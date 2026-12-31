# Finder receives absolute paths. Pass them as separate arguments to the CLI
# inside the selected copy, avoiding PATH search and stale app registrations.
{ lib, directory }:
let
  root = "Library/Services/Open in VS Code.workflow/Contents";
  cli = "${directory}/Visual Studio Code.app/Contents/Resources/app/bin/code";
  plist = lib.generators.toPlist { escape = true; };
  job = ''
    set -eu
    [ "$#" -gt 0 ] || exit 0
    for item do
      case "$item" in /*) ;; *) exit 64 ;; esac
    done
    export PATH=/usr/bin:/bin:/usr/sbin:/sbin
    unset VSCODE_IPC_HOOK_CLI NODE_OPTIONS NODE_REPL_EXTERNAL_MODULE
    exec "$HOME"/${lib.escapeShellArg cli} --reuse-window "$@"
  '';
in
assert directory != "" && !lib.hasPrefix "/" directory
  && builtins.all (part: part != "" && part != "." && part != "..") (lib.splitString "/" directory);
{
  "${root}/Info.plist".text = plist {
    NSServices = [{
      NSMenuItem.default = "Open in VS Code";
      NSMessage = "runWorkflowAsService";
      NSRequiredContext.NSApplicationIdentifier = "com.apple.finder";
      NSSendFileTypes = [ "public.item" ];
      NSSendTypes = [];
    }];
  };
  "${root}/document.wflow".text = plist {
    AMApplicationVersion = "2.10";
    AMDocumentVersion = "2";
    actions = [{
      action = {
        AMAccepts = {
          Container = "List";
          Optional = true;
          Types = [ "com.apple.cocoa.string" ];
        };
        AMProvides = {
          Container = "List";
          Types = [ "com.apple.cocoa.string" ];
        };
        AMApplication = [ "Automator" ];
        ActionBundlePath = "/System/Library/Automator/Run Shell Script.action";
        ActionName = "Run Shell Script";
        BundleIdentifier = "com.apple.RunShellScript";
        ActionParameters = {
          COMMAND_STRING = job;
          CheckedForUserDefaultShell = true;
          inputMethod = 1;
          shell = "/bin/sh";
          source = "";
        };
        AMActionVersion = "2.0.3";
        CFBundleVersion = "2.0.3";
        "Class Name" = "RunShellScriptAction";
        UUID = "2DDBA419-DFDD-46BF-93F1-3BEA5B141852";
        InputUUID = "D15ABEB9-C670-4609-BFE0-748F51BD1E4E";
        OutputUUID = "83C457D2-7ACC-49EC-9A25-E78120150608";
      };
    }];
    connectors = {};
    workflowMetaData = {
      serviceApplicationBundleID = "com.apple.finder";
      serviceApplicationPath = "/System/Library/CoreServices/Finder.app";
      serviceInputTypeIdentifier = "com.apple.Automator.fileSystemObject";
      serviceOutputTypeIdentifier = "com.apple.Automator.nothing";
      serviceProcessesInput = 0;
      useAutomaticInputType = 0;
      workflowTypeIdentifier = "com.apple.Automator.servicesMenu";
    };
  };
}
