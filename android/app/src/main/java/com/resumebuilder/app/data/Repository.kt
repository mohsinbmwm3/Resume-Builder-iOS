package com.resumebuilder.app.data

import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map
import java.time.Instant
import java.util.UUID

/** Typed access to the document table. Every write bumps nothing by itself: callers set `updatedAt`. */
class Repository(private val dao: DocStore) {

    // MARK: Resumes (photo lives in its own column)

    fun resumes(): Flow<List<Resume>> = dao.observe(Collection.Resume.raw).map { rows -> rows.mapNotNull(::resumeOf) }
    fun resume(id: UUID): Flow<Resume?> = dao.observeOne(Collection.Resume.raw, key(id)).map { it?.let(::resumeOf) }
    suspend fun getResume(id: UUID): Resume? = dao.get(Collection.Resume.raw, key(id))?.let(::resumeOf)
    suspend fun allResumes(): List<Resume> = dao.all(Collection.Resume.raw).mapNotNull(::resumeOf)

    suspend fun save(resume: Resume) = dao.put(rowOf(resume))
    suspend fun saveResumes(list: List<Resume>) = dao.putAll(list.map(::rowOf))
    suspend fun deleteResume(id: UUID) = dao.delete(Collection.Resume.raw, key(id))

    // MARK: Other collections

    fun coverLetters() = observe<CoverLetter>(Collection.CoverLetter)
    suspend fun save(x: CoverLetter) = put(Collection.CoverLetter, x.id, x.updatedAt, x)
    suspend fun deleteCoverLetter(id: UUID) = dao.delete(Collection.CoverLetter.raw, key(id))

    fun applications() = observe<JobApplication>(Collection.Application)
    suspend fun save(x: JobApplication) = put(Collection.Application, x.id, x.updatedAt, x)
    suspend fun deleteApplication(id: UUID) = dao.delete(Collection.Application.raw, key(id))

    fun careerProfiles() = observe<CareerProfile>(Collection.CareerProfile)
    suspend fun save(x: CareerProfile) = put(Collection.CareerProfile, x.id, x.updatedAt, x)

    fun careerItems() = observe<CareerItem>(Collection.CareerItem)
    suspend fun save(x: CareerItem) = put(Collection.CareerItem, x.id, x.updatedAt, x)
    suspend fun deleteCareerItem(id: UUID) = dao.delete(Collection.CareerItem.raw, key(id))

    fun achievements() = observe<Achievement>(Collection.Achievement)
    suspend fun save(x: Achievement) = put(Collection.Achievement, x.id, x.updatedAt, x)
    suspend fun deleteAchievement(id: UUID) = dao.delete(Collection.Achievement.raw, key(id))

    fun careerSkills() = observe<CareerSkill>(Collection.CareerSkill)
    suspend fun save(x: CareerSkill) = put(Collection.CareerSkill, x.id, x.updatedAt, x)
    suspend fun deleteCareerSkill(id: UUID) = dao.delete(Collection.CareerSkill.raw, key(id))

    // MARK: Raw access, for sync and storage

    suspend fun rows(c: Collection): List<DocRow> = dao.all(c.raw)
    suspend fun row(c: Collection, id: String): DocRow? = dao.get(c.raw, id.lowercase())
    suspend fun putRow(row: DocRow) = dao.put(row)
    suspend fun deleteRow(c: Collection, id: String) = dao.delete(c.raw, id.lowercase())
    suspend fun count(c: Collection) = dao.count(c.raw)
    suspend fun clearAll() = dao.clear()
    suspend fun wipe() = dao.clear()

    // MARK: Internals

    private inline fun <reified T> observe(c: Collection): Flow<List<T>> =
        dao.observe(c.raw).map { rows -> rows.mapNotNull { runCatching { DocJson.decode<T>(it.json) }.getOrNull() } }

    private suspend inline fun <reified T> put(c: Collection, id: UUID, updated: Instant, value: T) =
        dao.put(DocRow(c.raw, key(id), updated.toEpochMilli(), DocJson.encode(value)))

    companion object {
        /** Row ids are lower-case so lookups never depend on how a platform wrote the UUID. */
        fun key(id: UUID) = id.toString().lowercase()

        fun rowOf(r: Resume): DocRow =
            DocRow(Collection.Resume.raw, key(r.id), r.updatedAt.toEpochMilli(),
                DocJson.encode(r.copy(photo = null)), r.photo)

        fun resumeOf(row: DocRow): Resume? =
            runCatching { DocJson.decode<Resume>(row.json).let { if (row.photo != null) it.copy(photo = row.photo) else it } }.getOrNull()
    }
}
