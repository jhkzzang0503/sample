package demo.board;

import static com.tngtech.archunit.lang.syntax.ArchRuleDefinition.classes;
import static org.assertj.core.api.Assertions.assertThat;

import com.tngtech.archunit.core.domain.JavaClasses;
import com.tngtech.archunit.core.importer.ClassFileImporter;
import com.tngtech.archunit.core.importer.ImportOption;
import com.tngtech.archunit.lang.ArchRule;
import jakarta.persistence.Entity;
import java.util.List;
import java.util.regex.Pattern;
import org.junit.jupiter.api.Test;
import org.springframework.data.repository.Repository;
import org.springframework.stereotype.Controller;
import org.springframework.web.bind.annotation.RestController;

/** 폴더 규칙 (#1258 · README 「폴더 구조」) — 새 기능 폴더나 최상위 파일을 정했으면 여기 목록도 고친다. */
class ArchitectureTest {

    private static final String FEATURES = "admin|comment|image|member|notify|post";
    private static final String TOP = "ApiExceptionHandler|BoardApplication|BodyLimitFilter|SecurityConfig|TextRules|Times";

    private static final JavaClasses APP = new ClassFileImporter()
            .withImportOption(ImportOption.Predefined.DO_NOT_INCLUDE_TESTS)
            .importPackages("demo.board");

    /** 규칙을 어긴 것만 모아 둔 시험용 묶음 — 규칙이 정말 잡는지 본다. */
    private static final JavaClasses WRONG = new ClassFileImporter().importPackages("demo.archfixture");

    private static ArchRule 기능_폴더에_둔다(String root) {
        String features = Pattern.quote(root) + "\\.(" + FEATURES + ")\\..*";
        return classes().that().areAnnotatedWith(RestController.class)
                .or().areAnnotatedWith(Controller.class)
                .or().areAnnotatedWith(Entity.class)
                .or().areAssignableTo(Repository.class)
                .should().haveNameMatching(features)
                .because("컨트롤러 · 엔티티 · 저장소는 기능 폴더에 둔다");
    }

    private static ArchRule 최상위에는_정한_파일만(String root) {
        return classes().that().resideInAPackage(root).and().areTopLevelClasses()
                .should().haveNameMatching(Pattern.quote(root) + "\\.(" + TOP + ")")
                .because("최상위에는 앱 전체가 함께 쓰는 정한 파일만 둔다");
    }

    @Test
    void 컨트롤러_엔티티_저장소는_기능_폴더에() {
        기능_폴더에_둔다("demo.board").check(APP);
    }

    @Test
    void 최상위에는_정한_파일만() {
        최상위에는_정한_파일만("demo.board").check(APP);
    }

    @Test
    void 틀린_곳에_두면_걸린다() {
        List<String> 폴더 = 기능_폴더에_둔다("demo.archfixture").evaluate(WRONG).getFailureReport().getDetails();
        assertThat(폴더).anyMatch(line -> line.contains("MisplacedController"))
                .anyMatch(line -> line.contains("StrayController"));
        List<String> 최상위 = 최상위에는_정한_파일만("demo.archfixture").evaluate(WRONG).getFailureReport().getDetails();
        assertThat(최상위).singleElement().asString().contains("MisplacedController");
    }
}
