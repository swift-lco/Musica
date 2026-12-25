import TestFlows

@main
enum MusicaTestFlowsMain {
    static func main() async {
        await TestFlowCLI.run(MusicaFlowSuite.suite)
    }
}
