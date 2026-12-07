import XCTest
@testable import GigHive

final class GigHiveTests: XCTestCase {

    // MARK: - Phase 5 — Server-Authoritative Delete Eligibility

    /// Test 31 — a MediaEntry JSON payload that omits can_delete must decode with
    /// canDelete == false (backward compatibility with pre-Phase-2 servers).
    func testDelEligMissingCanDeleteDecodesAsFalse() throws {
        let json = """
        {
            "id": 7,
            "index": 0,
            "date": "2002-10-24",
            "org_name": "StormPigs",
            "duration": "19:00",
            "duration_seconds": 1140,
            "song_title": "Flesh Machine",
            "file_type": "video",
            "file_name": "clip.mp4",
            "url": "/media/clip.mp4",
            "thumbnail_url": null
        }
        """
        let entry = try JSONDecoder().decode(MediaEntry.self, from: Data(json.utf8))
        XCTAssertFalse(entry.canDelete, "canDelete must default to false when can_delete is absent")
    }

    /// Test 32 — the guest upload finalize path must never write to
    /// UploaderDeleteTokenStore. A delete_token present in the response is ignored;
    /// guest deletes authorize via GuestUploadRecord.statusNonce instead.
    func testDelEligGuestUploadDoesNotWriteTokenStore() throws {
        let host = "unit-test.gighive.invalid"
        try? UploaderDeleteTokenStore.clear(host: host)
        let preExistingRecords = GuestUploadRecord.load()
        defer {
            GuestUploadRecord.save(preExistingRecords)
            try? UploaderDeleteTokenStore.clear(host: host)
        }

        let resp = FinalizeResponse(
            id: 42,
            fileName: "guest.mp4",
            fileType: "video",
            mimeType: "video/mp4",
            sizeBytes: 1234,
            checksumSha256: "deadbeef",
            eventDate: "2026-01-01",
            orgName: "UnitTestOrg",
            eventType: "other",
            label: nil,
            deleteToken: "must-not-be-stored",
            statusNonce: "nonce-unit-test-32",
            uploadJobId: 99
        )
        persistGuestUploadRecord(
            from: resp,
            eventName: "UnitTestOrg — 2026-01-01",
            baseURLString: "https://\(host)"
        )

        XCTAssert(
            GuestUploadRecord.load().contains { $0.statusNonce == "nonce-unit-test-32" },
            "GuestUploadRecord must be persisted for the uploaded asset"
        )
        XCTAssertTrue(
            try UploaderDeleteTokenStore.load(host: host).isEmpty,
            "Guest upload must not write any entry to UploaderDeleteTokenStore"
        )
    }
}
