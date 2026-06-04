// =============================================================
//  GenMyVexRiscv.scala
//  VexRiscv 코어 생성 스크립트 (SpinalHDL)
//
//  설정:
//    - rv32i (곱셈/나눗셈 없음, LFE5U-12 리소스 절약)
//    - 2스테이지 파이프라인 (In-order, no cache)
//    - Machine mode CSR (표준 RISC-V 인터럽트)
//    - resetVector = 0x00000000 (attosoc_vex.v 메모리 맵에 맞춤)
//    - iBusSimple + dBusSimple (캐시 없음, attosoc_vex.v 브릿지와 호환)
//
//  사용법 (get_vexriscv.bat에서 자동 실행):
//    sbt "runMain GenMyVexRiscv"
//
//  출력: VexRiscv.v
//  포트 목록:
//    clk, reset (active-HIGH)
//    iBus_cmd_valid/ready, iBus_cmd_payload_pc
//    iBus_rsp_valid, iBus_rsp_payload_error, iBus_rsp_payload_inst
//    dBus_cmd_valid/ready, dBus_cmd_payload_wr/address/data/size
//    dBus_rsp_valid, dBus_rsp_payload_data
//    timerInterrupt, externalInterrupt, softwareInterrupt
// =============================================================

package vexriscv.demo

import spinal.core._
import vexriscv._
import vexriscv.plugin._

object GenMyVexRiscv extends App {

  val spinalConfig = SpinalConfig(
    defaultConfigForClockDomains = ClockDomainConfig(
      clockEdge        = RISING,
      resetKind        = spinal.core.ASYNC,
      resetActiveLevel = HIGH        // active-HIGH reset
    ),
    targetDirectory = "."
  )

  spinalConfig.generateVerilog {

    val cpu = new VexRiscv(
      config = VexRiscvConfig(
        plugins = List(

          // ── 명령어 버스 (simple, no cache) ──────────────────
          new IBusSimplePlugin(
            resetVector          = 0x00000000L,  // RAM 시작 주소
            cmdForkOnSecondStage = false,
            cmdForkPersistence   = false,
            prediction           = NONE,
            catchAccessFault     = false,
            compressedGen        = false
          ),

          // ── 데이터 버스 (simple, no cache) ───────────────────
          new DBusSimplePlugin(
            catchAddressMisaligned = false,
            catchAccessFault       = false
          ),

          // ── Machine-mode CSR (인터럽트 지원) ─────────────────
          //    mtvec / mepc / mstatus / mie / mip / mcause
          new CsrPlugin(CsrPluginConfig.smallest),

          // ── 기본 플러그인 ─────────────────────────────────────
          new DecoderSimplePlugin(
            catchIllegalInstruction = false
          ),
          new RegFilePlugin(
            regFileReadyKind = plugin.SYNC,
            zeroBoot         = false
          ),
          new IntAluPlugin,
          new SrcPlugin(
            separatedAddSub  = false,
            executeInsertion = true
          ),
          new LightShifterPlugin,
          new HazardSimplePlugin(
            bypassExecute        = true,
            bypassMemory         = true,
            bypassWriteBack      = true,
            bypassWriteBackBuffer = true,
            pessimisticUseSrc    = false,
            pessimisticWriteRegFile = false,
            pessimisticAddressMatch = false
          ),
          new BranchPlugin(
            earlyBranch             = false,
            catchAddressMisaligned  = false
          ),

          // ── 디버그용 YAML 생성 (옵션) ─────────────────────────
          new YamlPlugin("VexRiscv_cpu.yaml")
        )
      )
    )
    cpu
  }

  println("VexRiscv.v 생성 완료!")
  println("attosoc_vex.v 와 함께 빌드하세요.")
}
