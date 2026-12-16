// Copyright © 2015–2026 Adrak Studio LLC

import CoreModelKit
import XCTest

@testable import Clocker

class SearchDataSourceTests: XCTestCase {
    private var subject: SearchDataSource!

    private func setupSubject(searchText: String = "") {
        let mockSearchField = NSSearchField()
        mockSearchField.stringValue = searchText
        subject = SearchDataSource(with: mockSearchField, location: .preferences)
    }

    private func setupMockData() {
        subject.searchTimezones("los")
        XCTAssertTrue(subject.calculateChangesets())

        let mockTimezone = TimezoneData()
        mockTimezone.timezoneID = "PST"
        mockTimezone.formattedAddress = "Los Angeles"
        subject.setFilteredArrayValue([mockTimezone])

        subject.searchTimezones("los")
        XCTAssertTrue(subject.calculateChangesets())
    }

    override func tearDownWithError() throws {
        subject = nil
        try super.tearDownWithError()
    }

    func testSearchTimezones() {
        setupSubject(searchText: "")
        // Test capitalized string
        subject.searchTimezones("MUMBAI")
        XCTAssert(subject.timezoneFilteredArray.isEmpty == false)

        // Test sentence-cased string
        subject.searchTimezones("Delhi")
        XCTAssert(subject.timezoneFilteredArray.isEmpty == false)

        // Test lower-cased string
        subject.searchTimezones("california")
        XCTAssert(subject.timezoneFilteredArray.isEmpty == false)
    }

    func testOfflineCountrySearch() {
        setupSubject(searchText: "Korea")
        func zones(_ query: String) -> [String] {
            subject.searchTimezones(query)
            return subject.timezoneFilteredArray.map(\.formattedName)
        }
        XCTAssertEqual(zones("Korea"), ["Asia/Seoul", "Asia/Pyongyang"])
        for query in ["韩国", " south KOREA ", "KR", "Seoul"] {
            XCTAssertEqual(zones(query), ["Asia/Seoul"])
        }
        XCTAssertEqual(zones("日本"), ["Asia/Tokyo"])
        XCTAssertEqual(Set(zones("中国")), ["Asia/Shanghai", "Asia/Urumqi"])
        XCTAssertTrue(zones("USA").contains("America/New_York"))
        XCTAssertTrue(zones("UK").contains("Europe/London"))
        XCTAssertTrue(zones("India").contains { ["Asia/Calcutta", "Asia/Kolkata"].contains($0) })
        XCTAssertTrue(zones("UTC").contains("UTC"))
        XCTAssertTrue(zones("AOE").contains("Anywhere on Earth"))
        XCTAssertFalse(zones("GMT").isEmpty)
        XCTAssertTrue(zones("PST").contains("America/Los_Angeles"))
        XCTAssertTrue(zones("California").contains("America/Los_Angeles"))
    }

    func testEqualLengthSearchAndMixedSelection() {
        setupSubject(searchText: "KR")
        subject.searchTimezones("KR")
        XCTAssertTrue(subject.calculateChangesets())
        subject.searchTimezones("JP")
        XCTAssertTrue(subject.calculateChangesets())
        subject.setFilteredArrayValue([TimezoneData()])
        subject.searchTimezones("Korea")
        XCTAssertTrue(subject.calculateChangesets())
        XCTAssertEqual(subject.retrieveSelectedTimezone(1).formattedName, "Asia/Seoul")
        XCTAssertEqual(subject.retrieveSelectedTimezone(2).formattedName, "Asia/Pyongyang")
    }

    func testCalculateChangesets() {
        setupSubject(searchText: "los")
        setupMockData()

        subject.cleanupFilterArray()
        subject.searchTimezones("los")
        XCTAssertTrue(subject.calculateChangesets())
    }

    func testRetrieveResult() throws {
        setupSubject(searchText: "los")
        setupMockData()

        // 0 will translate to a city search result
        let result1 = subject.retrieveResult(0)
        let unwrap = try XCTUnwrap(result1)
        if let metadata = unwrap as? CoreModelKit.TimezoneData {
            XCTAssert(metadata.timezoneID == "PST")
        }

        // 1 will translate to a timezone search result
        let result2 = subject.retrieveResult(1)
        let unwrap2 = try XCTUnwrap(result2)
        if let metadata = unwrap2 as? TimezoneMetadata {
            XCTAssertEqual(metadata.timezone.name, subject.timezoneFilteredArray.first?.timezone.name)
        }

        // Test placeForRow
        let rowType = subject.placeForRow(0)
        XCTAssert(rowType == .city)

        let rowType1 = subject.placeForRow(1)
        XCTAssert(rowType1 == .timezone)

        // Test count
        XCTAssertEqual(subject.resultsCount(), subject.timezoneFilteredArray.count + 1)

        // Test retrieveFilteredResultFromGoogleAPI
        let firstResult = try XCTUnwrap(subject.retrieveFilteredResultFromGoogleAPI(0))
        XCTAssert(firstResult.timezoneID == "PST")
        // filteredArray should only have a count of 1
        XCTAssertNil(subject.retrieveFilteredResultFromGoogleAPI(1))
    }

    func testTableViewDataSourceMethods() {
        let mockTableView = NSTableView(frame: CGRect.zero)
        setupSubject(searchText: "los")
        setupMockData()

        let resultsCount = subject.numberOfRows(in: mockTableView)
        XCTAssertEqual(resultsCount, subject.timezoneFilteredArray.count + 1)
        XCTAssert(subject.tableView(mockTableView, heightOfRow: 0) == 30)
    }

    func testRetrieveSelectedTimezone() {
        setupSubject(searchText: "los")
        setupMockData()

        let result = subject.retrieveSelectedTimezone(1)
        XCTAssertEqual(result.timezone.name, subject.timezoneFilteredArray.first?.timezone.name)
    }

    func testRetrieveSelectedTimezoneWithEmptySearchField() {
        // Setup subject with an empty search field
        setupSubject(searchText: UserDefaultKeys.emptyString)
        subject.searchTimezones("los")
        XCTAssertFalse(subject.calculateChangesets())

        let mockTimezone = TimezoneData()
        mockTimezone.timezoneID = "PST"
        mockTimezone.formattedAddress = "Los Angeles"
        subject.setFilteredArrayValue([mockTimezone])

        subject.searchTimezones("los")
        XCTAssertFalse(subject.calculateChangesets())

        let result = subject.retrieveSelectedTimezone(1)
        XCTAssert(result.timezone.abbreviation == "GMT")
    }

    func testRetrieveSelectedTimezoneWithEmptySearchFieldWithoutSearchResults() {
        // Setup subject with an empty search field
        setupSubject(searchText: "los")
        setupMockData()
        subject.cleanupFilterArray()

        let result = subject.retrieveResult(0)
        XCTAssertNil(result)
    }
}
