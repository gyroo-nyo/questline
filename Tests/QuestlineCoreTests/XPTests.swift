import Testing
@testable import QuestlineCore

@Test func doneWantsTheRightProof() {
    let none = Proof()
    #expect(Proof.missing(for: "DSA: Two Sum (Arrays) · 40 min · ⚔️ DSA Training Log", none) != nil)
    #expect(Proof.missing(for: "DSA: Two Sum", Proof(solves: 1)) == nil)
    #expect(Proof.missing(for: "DSA: Two Sum", Proof(commits: 3)) != nil)   // commits don't prove a solve
    #expect(Proof.missing(for: "Nova Stage 1: What is an Intent? · 🤖 Nova Code Study Guide", none) != nil)
    #expect(Proof.missing(for: "Nova Stage 1", Proof(xcodeMinutes: 9)) != nil)
    #expect(Proof.missing(for: "Nova Stage 1", Proof(xcodeMinutes: 10)) == nil)
    #expect(Proof.missing(for: "Apply to Razorpay", none) == nil)   // nothing to check
}
