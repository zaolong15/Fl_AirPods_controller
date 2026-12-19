package android.annotation

/** Minimal JVM stand-in for android.annotation.SuppressLint. */
@Retention(AnnotationRetention.SOURCE)
@Target(
    AnnotationTarget.CLASS,
    AnnotationTarget.FUNCTION,
    AnnotationTarget.FIELD,
    AnnotationTarget.PROPERTY,
    AnnotationTarget.VALUE_PARAMETER,
    AnnotationTarget.LOCAL_VARIABLE,
    AnnotationTarget.EXPRESSION,
)
annotation class SuppressLint(vararg val value: String)
