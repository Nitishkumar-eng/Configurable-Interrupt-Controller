`timescale 1ns/1ps
module test #(parameter N=8, P=3);
    reg pclk=0,presetn=0,psel=0,penable=0,pwrite=0;
    reg [N-1:0] sources=0;
    reg [7:0] paddr=0;
    reg [31:0] pwdata=0;
    reg [3:0] pstrb=0;
    wire [31:0] prdata;
    wire pready,pslverr,irq;
    wire [5:0] irq_id;
    irq_ctrl #(.N(N),.P(P)) dut(.*);
    always #5 pclk=~pclk;
    integer fd,rc,trace,t=0,claims=0,completes=0,errors=0;
    reg [1:0] phase;
    reg [5:0] id0,id1;
    reg [N-1:0] pend0,act0,pend1,act1;
    reg [31:0] rdata;
    reg err;
    initial begin
        fd=$fopen("build/vectors.txt","r");
        if (!fd) $fatal(1,"no vectors");
        if ($test$plusargs("trace")) begin
            $dumpfile("build/controller.vcd");
            $dumpvars(0,test);
            trace=$fopen("build/samples.csv","w");
            $fdisplay(trace,"cycle,source,claim,complete,pending,active,irq");
        end
        @(negedge pclk);
        while (!$feof(fd)) begin
            rc=$fscanf(fd,"%h %h %h %h %h %h %h %h %h %h %h %h %h %h %h\n",
              presetn,sources,phase,pwrite,paddr,pwdata,pstrb,id0,rdata,err,pend0,act0,id1,pend1,act1);
            if (rc!=15) $fatal(1,"bad vector %0d",t);
            psel=phase!=0;
            penable=phase==2;
            #2;
            if (pready!==1 || pslverr!==err || irq_id!==id0 || irq!==(id0!=0) ||
                (presetn && (dut.pending!==pend0 || dut.active!==act0)) ||
                (penable && !pwrite && prdata!==rdata))
                $fatal(1,"pre cycle %0d addr=%h ID=%d/%d data=%h/%h err=%b/%b",t,paddr,irq_id,id0,prdata,rdata,pslverr,err);
            if (pslverr) errors++;
            if (|dut.claim) claims++;
            if (|dut.done) completes++;
            if ($test$plusargs("trace") && t>=6 && t<=20)
                $fdisplay(trace,"%0d,%b,%b,%b,%b,%b,%b",t,sources[0],dut.claim[0],dut.done[0],
                          dut.pending[0],dut.active[0],irq);
            @(posedge pclk);
            #1;
            if (dut.pending!==pend1 || dut.active!==act1 || irq_id!==id1 || irq!==(id1!=0))
                $fatal(1,"post cycle %0d pending=%h/%h active=%h/%h ID=%d/%d",t,dut.pending,pend1,dut.active,act1,irq_id,id1);
            t++;
            @(negedge pclk);
        end
        if (t<9000 || claims==0 || completes==0 || errors==0) $fatal(1,"incomplete");
        $display("PASS N=%0d P=%0d cycles=%0d claims=%0d completions=%0d error_responses=%0d",N,P,t,claims,completes,errors);
        $finish;
    end
endmodule
