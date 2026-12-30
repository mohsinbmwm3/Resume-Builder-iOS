package com.resumebuilder.app.data

import android.content.Context
import androidx.room.ColumnInfo
import androidx.room.Dao
import androidx.room.Database
import androidx.room.Entity
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.Query
import androidx.room.Room
import androidx.room.RoomDatabase
import kotlinx.coroutines.flow.Flow

/** The seven kinds of document. Names are the same as on iPhone and the sync server. */
enum class Collection(val raw: String) {
    Resume("resume"), CoverLetter("coverLetter"), Application("application"),
    CareerProfile("careerProfile"), CareerItem("careerItem"), Achievement("achievement"),
    CareerSkill("careerSkill");

    companion object { fun from(raw: String) = entries.firstOrNull { it.raw == raw } }
}

/**
 * One row per document. The JSON is exactly what is synced (so other platforms can read it). A resume's
 * photo is kept in its own column so lists don't have to load it.
 */
@Entity(tableName = "docs", primaryKeys = ["collection", "id"])
class DocRow(
    @ColumnInfo(name = "collection") val collection: String,
    @ColumnInfo(name = "id") val id: String,
    @ColumnInfo(name = "updatedAt") val updatedAt: Long,
    @ColumnInfo(name = "json") val json: String,
    @ColumnInfo(name = "photo", typeAffinity = ColumnInfo.BLOB) val photo: ByteArray? = null
)

@Dao
interface DocDao {
    @Query("SELECT * FROM docs WHERE collection = :c ORDER BY updatedAt DESC")
    fun observe(c: String): Flow<List<DocRow>>

    @Query("SELECT * FROM docs WHERE collection = :c ORDER BY updatedAt DESC")
    suspend fun all(c: String): List<DocRow>

    @Query("SELECT * FROM docs WHERE collection = :c AND id = :id LIMIT 1")
    suspend fun get(c: String, id: String): DocRow?

    @Query("SELECT * FROM docs WHERE collection = :c AND id = :id LIMIT 1")
    fun observeOne(c: String, id: String): Flow<DocRow?>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun put(row: DocRow)

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun putAll(rows: List<DocRow>)

    @Query("DELETE FROM docs WHERE collection = :c AND id = :id")
    suspend fun delete(c: String, id: String)

    @Query("DELETE FROM docs")
    suspend fun clear()

    @Query("SELECT COUNT(*) FROM docs WHERE collection = :c")
    suspend fun count(c: String): Int
}

@Database(entities = [DocRow::class], version = 1, exportSchema = false)
abstract class AppDatabase : RoomDatabase() {
    abstract fun docs(): DocDao

    companion object {
        fun open(context: Context): AppDatabase =
            Room.databaseBuilder(context, AppDatabase::class.java, "resume-builder.db").build()
    }
}
