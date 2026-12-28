import Foundation
import SwiftData
import FirebaseFirestore

/// 將使用者自己的單字與學習紀錄同步到 Firestore。
/// sourceRaw == "pack" 的內建字卡永遠只保留在本機，不會上傳、修改或刪除。
@MainActor
enum CloudSyncService {
    private static let database = Firestore.firestore()

    static func sync(userID: String, context: ModelContext) async throws {
        UserDefaults.standard.set(userID, forKey: "activeUserID")
        let userReference = database.collection("users").document(userID)
        try await syncProfile(userID: userID)
        let localWords = try context.fetch(FetchDescriptor<Word>())
        let localLogs = try context.fetch(FetchDescriptor<StudyLog>())

        // 第一次登入時，把既有的「查詢／手動建立」資料認領給目前帳號。
        for word in localWords where word.sourceRaw != "pack" && word.ownerID == "local" {
            word.ownerID = userID
        }
        for log in localLogs where log.ownerID == "local" {
            log.ownerID = userID
        }

        try await downloadWords(from: userReference, context: context)
        try await downloadLogs(from: userReference, context: context)
        try await uploadWords(localWords.filter { $0.sourceRaw != "pack" && $0.ownerID == userID }, to: userReference)
        try await uploadLogs(localLogs.filter { $0.ownerID == userID }, to: userReference)
        context.scheduleDeferredSave()
    }

    static func syncProfile(userID: String) async throws {
        let reference = database.collection("users").document(userID).collection("settings").document("profile")
        let snapshot = try await getDocument(reference)
        let defaults = UserDefaults.standard

        if let data = snapshot.data(), !data.isEmpty {
            // 雲端還寫著「尚未完成引導」，但本機已經完成：代表雲端是舊資料，以本機為準並更新雲端
            let cloudCompleted = data["hasCompletedOnboarding"] as? Bool ?? false
            if !cloudCompleted && defaults.bool(forKey: "hasCompletedOnboarding") {
                try await saveProfile(userID: userID)
                return
            }

            if let value = data["profileNickname"] as? String { defaults.set(value, forKey: "profileNickname") }
            if let value = data["profileLevel"] as? String { defaults.set(value, forKey: "profileLevel") }
            if let value = data["profileInterests"] as? String { defaults.set(value, forKey: "profileInterests") }
            if let value = data["dailyGoal"] as? Int { defaults.set(value, forKey: "dailyGoal") }
            if let value = data["hasCompletedOnboarding"] as? Bool { defaults.set(value, forKey: "hasCompletedOnboarding") }
            if let value = data["appearanceMode"] as? String { defaults.set(value, forKey: "appearanceMode") }
            if let value = data["interfaceLanguage"] as? String { defaults.set(value, forKey: "interfaceLanguage") }
            if let value = data["profileAvatarData"] as? String { defaults.set(value, forKey: "profileAvatarData") }
        } else {
            try await saveProfile(userID: userID)
        }
    }

    static func saveProfile(userID: String) async throws {
        let defaults = UserDefaults.standard
        let data: [String: Any] = [
            "profileNickname": defaults.string(forKey: "profileNickname") ?? "",
            "profileLevel": defaults.string(forKey: "profileLevel") ?? "B1",
            "profileInterests": defaults.string(forKey: "profileInterests") ?? "[]",
            "dailyGoal": defaults.integer(forKey: "dailyGoal") == 0 ? 10 : defaults.integer(forKey: "dailyGoal"),
            "hasCompletedOnboarding": defaults.bool(forKey: "hasCompletedOnboarding"),
            "appearanceMode": defaults.string(forKey: "appearanceMode") ?? "system",
            "interfaceLanguage": defaults.string(forKey: "interfaceLanguage") ?? "zh-Hant",
            "profileAvatarData": defaults.string(forKey: "profileAvatarData") ?? ""
        ]
        try await setData(data, on: database.collection("users").document(userID).collection("settings").document("profile"))
    }

    private static func downloadWords(from userReference: DocumentReference, context: ModelContext) async throws {
        let snapshot = try await getDocuments(userReference.collection("words"))
        let localWords = try context.fetch(FetchDescriptor<Word>())

        for document in snapshot.documents {
            let data = document.data()
            guard let term = data["term"] as? String,
                  let meaningZH = data["meaningZH"] as? String else { continue }

            let id = UUID(uuidString: data["id"] as? String ?? document.documentID) ?? UUID()
            let word = localWords.first { $0.id == id } ?? Word(
                term: term,
                partOfSpeech: data["partOfSpeech"] as? String ?? "",
                meaningZH: meaningZH,
                definitionEN: data["definitionEN"] as? String ?? "",
                exampleEN: data["exampleEN"] as? String ?? "",
                exampleZH: data["exampleZH"] as? String ?? "",
                level: data["level"] as? String ?? "B1",
                source: data["sourceRaw"] as? String ?? "lookup"
            )

            word.id = id
            word.ownerID = userReference.documentID
            word.term = term
            word.partOfSpeech = data["partOfSpeech"] as? String ?? word.partOfSpeech
            word.partOfSpeechEN = data["partOfSpeechEN"] as? String ?? word.partOfSpeechEN
            word.category = data["category"] as? String ?? word.category
            word.categoryEN = data["categoryEN"] as? String ?? word.categoryEN
            word.topicsJSON = data["topicsJSON"] as? String ?? word.topicsJSON
            word.topicsENJSON = data["topicsENJSON"] as? String ?? word.topicsENJSON
            word.meaningZH = meaningZH
            word.definitionEN = data["definitionEN"] as? String ?? word.definitionEN
            word.definitionENText = data["definitionENText"] as? String ?? word.definitionENText
            word.exampleEN = data["exampleEN"] as? String ?? word.exampleEN
            word.exampleZH = data["exampleZH"] as? String ?? word.exampleZH
            word.level = data["level"] as? String ?? word.level
            word.note = data["note"] as? String ?? word.note
            word.noteEN = data["noteEN"] as? String ?? word.noteEN
            word.sourceSentence = data["sourceSentence"] as? String ?? word.sourceSentence
            word.examplesJSON = data["examplesJSON"] as? String ?? word.examplesJSON
            word.sensesJSON = data["sensesJSON"] as? String ?? word.sensesJSON
            word.sourceRaw = data["sourceRaw"] as? String ?? word.sourceRaw
            word.isFavorite = data["isFavorite"] as? Bool ?? word.isFavorite
            word.box = data["box"] as? Int ?? word.box
            word.correctCount = data["correctCount"] as? Int ?? word.correctCount
            word.wrongCount = data["wrongCount"] as? Int ?? word.wrongCount
            word.createdAt = (data["createdAt"] as? Timestamp)?.dateValue() ?? word.createdAt
            word.lastStudied = (data["lastStudied"] as? Timestamp)?.dateValue()
            word.nextReview = (data["nextReview"] as? Timestamp)?.dateValue()

            if word.modelContext == nil {
                context.insert(word)
            }
        }
    }

    private static func uploadWords(_ words: [Word], to userReference: DocumentReference) async throws {
        for word in words {
            let data: [String: Any] = [
                "id": word.id.uuidString,
                "ownerID": word.ownerID,
                "term": word.term,
                "partOfSpeech": word.partOfSpeech,
                "partOfSpeechEN": word.partOfSpeechEN,
                "category": word.category,
                "categoryEN": word.categoryEN,
                "topicsJSON": word.topicsJSON,
                "topicsENJSON": word.topicsENJSON,
                "meaningZH": word.meaningZH,
                "definitionEN": word.definitionEN,
                "definitionENText": word.definitionENText,
                "exampleEN": word.exampleEN,
                "exampleZH": word.exampleZH,
                "level": word.level,
                "note": word.note,
                "noteEN": word.noteEN,
                "sourceSentence": word.sourceSentence,
                "examplesJSON": word.examplesJSON,
                "sensesJSON": word.sensesJSON,
                "sourceRaw": word.sourceRaw,
                "isFavorite": word.isFavorite,
                "createdAt": word.createdAt,
                "box": word.box,
                "correctCount": word.correctCount,
                "wrongCount": word.wrongCount,
                "lastStudied": word.lastStudied ?? NSNull(),
                "nextReview": word.nextReview ?? NSNull()
            ]
            try await setData(data, on: userReference.collection("words").document(word.id.uuidString))
        }
    }

    private static func downloadLogs(from userReference: DocumentReference, context: ModelContext) async throws {
        let snapshot = try await getDocuments(userReference.collection("logs"))
        let localLogs = try context.fetch(FetchDescriptor<StudyLog>())
        let localWords = try context.fetch(FetchDescriptor<Word>())

        for document in snapshot.documents {
            let data = document.data()
            let id = UUID(uuidString: data["id"] as? String ?? document.documentID) ?? UUID()
            guard !localLogs.contains(where: { $0.id == id }) else { continue }

            let kind = StudyKind(rawValue: data["kindRaw"] as? String ?? StudyKind.learn.rawValue) ?? .learn
            let log = StudyLog(kind: kind, isCorrect: data["isCorrect"] as? Bool ?? true)
            log.id = id
            log.ownerID = userReference.documentID
            log.date = (data["date"] as? Timestamp)?.dateValue() ?? Date()
            if let wordID = data["wordID"] as? String,
               let uuid = UUID(uuidString: wordID) {
                log.word = localWords.first { $0.id == uuid }
            }
            context.insert(log)
        }
    }

    private static func uploadLogs(_ logs: [StudyLog], to userReference: DocumentReference) async throws {
        for log in logs {
            var data: [String: Any] = [
                "id": log.id.uuidString,
                "ownerID": log.ownerID,
                "date": log.date,
                "kindRaw": log.kindRaw,
                "isCorrect": log.isCorrect
            ]
            if let wordID = log.word?.id.uuidString {
                data["wordID"] = wordID
            }
            try await setData(data, on: userReference.collection("logs").document(log.id.uuidString))
        }
    }

    private static func getDocuments(_ reference: CollectionReference) async throws -> QuerySnapshot {
        try await withCheckedThrowingContinuation { continuation in
            reference.getDocuments { snapshot, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let snapshot {
                    continuation.resume(returning: snapshot)
                } else {
                    continuation.resume(throwing: SyncError.emptyResponse)
                }
            }
        }
    }

    private static func getDocument(_ reference: DocumentReference) async throws -> DocumentSnapshot {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<DocumentSnapshot, Error>) in
            reference.getDocument { snapshot, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let snapshot {
                    continuation.resume(returning: snapshot)
                } else {
                    continuation.resume(throwing: SyncError.emptyResponse)
                }
            }
        }
    }

    private static func setData(_ data: [String: Any], on reference: DocumentReference) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            reference.setData(data, merge: true) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
    }

    private enum SyncError: LocalizedError {
        case emptyResponse

        var errorDescription: String? { "雲端同步沒有回傳資料。" }
    }
}
