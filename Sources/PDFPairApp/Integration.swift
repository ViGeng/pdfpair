import PairCore
import PairPDF
import PairTransport

@MainActor
func liveModel() -> Workspace {
  Workspace(
    engine: liveEngine(), store: LocalCredentials(), client: { TUMClient(apiKey: $0) })
}

func liveEngine() -> any PDFEngine { DocumentEngine() }
