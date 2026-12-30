import Arguments
import Foundation

@main
enum MusicaCommand: ArgumentCommand {
    static let name = "musica"
    static let defaultChild = HelpCommand.self

    static let children: [ArgumentCommandType] = [
        HelpCommand.self,
        SeparateCommand.self,
        SoloCommand.self,
    ]

    enum HelpCommand: RunnableArgumentCommand {
        static let name = "help"

        static func run(
            _ invocation: ParsedInvocation
        ) async throws {
            print(
                ArgumentHelpRenderer().render(
                    command: try MusicaCommand.spec()
                )
            )
        }
    }

    static func main() async {
        await ArgumentProgram.main(
            command: Self.self
        )
    }
}
