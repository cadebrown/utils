# Share agent skills people can inspect

A useful skill teaches a repeatable workflow. It names its inputs, when to use it, what to do, what to verify and when to stop. A one-line personal preference is usually a poor reason to create a skill.

## Publication checklist

1. Establish origin. Identify the author and any upstream project, license and attribution obligations. Permission to install something locally does not by itself settle redistribution. Keep unresolved material out of public releases.
2. Write a clear trigger and an equally clear case where the skill should stay out of the way. Describe prerequisites, supported tools and visible side effects.
3. Replace hostnames, transcripts, account paths, project details and credentials with synthetic cases. Separate a portable method from the private policy that selects its inputs.
4. Follow the [Agent Skills specification](https://agentskills.io/specification). A skill has a `SKILL.md` entry point. Keep optional scripts, references and assets close to it. Check how the intended client [discovers and invokes skills](https://learn.chatgpt.com/docs/build-skills).
5. Test a successful invocation, a near miss and a missing dependency. A dry run should describe possible writes without doing them. Verify behavior in the intended client before claiming compatibility.
6. Document installation, updates, removal, tested versions and limitations. Give each installed skill one owner. A reference to an upstream package can be the right public artifact when its source is maintained elsewhere.

## Example review

Imagine a skill that explains how to verify a backup. A synthetic archive and expected filenames let another user exercise the method. An example should restore only inside an isolated directory, compare known results, describe missing files and avoid claiming success from a zero exit code alone. The consumer supplies the actual backup location, recovery policy and authorization.

A prompt embedded in a skill does not grant permission to modify a system or publish content. Keep the requested scope and the user's approvals explicit.
