// Single-target interrupt controller. All inputs are synchronous to pclk.
module irq_ctrl #(
    parameter integer N=8, P=3
) (
    input wire pclk, presetn,
    input wire [N-1:0] sources,
    input wire psel, penable, pwrite,
    input wire [7:0] paddr,
    input wire [31:0] pwdata,
    input wire [3:0] pstrb,
    output reg [31:0] prdata,
    output wire pready, pslverr, irq,
    output reg [5:0] irq_id
);
    if (N<1 || N>32 || P<1 || P>8) begin : invalid_config
        initial $fatal(1,"Expected N=1..32 and P=1..8");
    end
    localparam EN=0, MODE=4, PEND=8, ACTIVE=12, LIMIT=16, CLAIM=20,
               FORCE_SET=24, CLEAR=28, PEEK=32, PRIORITIES=64;
    reg [N-1:0] enabled, rising, pending, active, previous;
    reg [P-1:0] threshold, best;
    reg [P-1:0] rank_q [0:N-1];
    wire [N-1:0] eligible = pending & enabled & ~active;
    integer i;
    // Strict comparison preserves the lower ID on ties.
    always @* begin
        best=threshold;
        irq_id=0;
        for (i=0;i<N;i=i+1)
            if (presetn && eligible[i] && rank_q[i]>best) begin
                irq_id=i+1;
                best=rank_q[i];
            end
    end
    assign irq=|irq_id;
    assign pready=1'b1;
    wire transfer=presetn && psel && penable;
    wire [31:0] bytes={{8{pstrb[3]}},{8{pstrb[2]}},{8{pstrb[1]}},{8{pstrb[0]}}};
    wire [31:0] data=pwdata & bytes;
    wire [N-1:0] complete_bit=32'b1 << (data-1);
    wire [N-1:0] winner=32'b1 << (irq_id-1);
    wire priority_addr=paddr>=PRIORITIES && paddr<PRIORITIES+4*N && paddr[1:0]==0;
    wire [4:0] index=(paddr-PRIORITIES)>>2;
    reg invalid;
    always @* begin
        invalid=0;
        prdata=0;
        case (paddr)
            EN: prdata=enabled;
            MODE: prdata=rising;
            PEND: begin prdata=pending; invalid=pwrite; end
            ACTIVE: begin prdata=active; invalid=pwrite; end
            LIMIT: prdata=threshold;
            PEEK: begin prdata=irq_id; invalid=pwrite; end
            CLAIM: begin
                prdata=irq_id;
                if (pwrite)
                    invalid=!pstrb[0] || data==0 || data>N || !(|(active & complete_bit));
            end
            FORCE_SET,CLEAR: invalid=!pwrite;
            default: if (priority_addr) prdata=rank_q[index]; else invalid=1;
        endcase
    end
    assign pslverr=transfer && invalid;
    wire wr=transfer && pwrite && !invalid;
    wire [N-1:0] claim=(transfer && !pwrite && paddr==CLAIM && irq) ? winner : 0;
    wire [N-1:0] done=(wr && paddr==CLAIM) ? complete_bit : 0;
    wire [N-1:0] inject=(wr && paddr==FORCE_SET) ? data : 0;
    wire [N-1:0] clear_bits=(wr && paddr==CLEAR) ? data : 0;
    // An edge during service queues one notification. A persistent level
    // re-enters arbitration on completion, never on the claim itself.
    wire [N-1:0] edges=sources & rising & ~previous;
    wire [N-1:0] levels=sources & ~rising & (~active | done) & ~claim;
    integer k;
    always @(posedge pclk) begin
        if (!presetn) begin
            enabled<=0;
            rising<=0;
            threshold<=0;
            previous<=0;
            active<=0;
            pending<=0;
            for (k=0;k<N;k=k+1) rank_q[k]<=0;
        end else begin
            previous<=sources;
            active<=(active & ~done) | claim;
            pending<=(pending & ~claim & ~clear_bits) | edges | levels | inject;
            if (wr) begin
                case (paddr)
                    EN: enabled<=(enabled & ~bytes) | data;
                    MODE: rising<=(rising & ~bytes) | data;
                    LIMIT: if (pstrb[0]) threshold<=pwdata;
                    default: if (priority_addr && pstrb[0]) rank_q[index]<=pwdata;
                endcase
            end
        end
    end

`ifdef FORMAL
    // Local safety invariants hold even from an arbitrary starting state.
    reg past_valid=0;
    always @(posedge pclk) begin
        past_valid<=1;
        assert (irq_id<=N);
        assert ((claim & (claim-1'b1))==0);
        assert ((claim & ~eligible)==0);
        assert ((done & ~active)==0);
        if (pslverr) assert (!(|claim || |done || wr));
        if (past_valid) begin
            if (!$past(presetn)) assert (active==0 && pending==0 && enabled==0);
            else begin
                assert ((active & $past(claim))==$past(claim));
                assert ((active & $past(done))==0);
                assert ((pending & $past(edges))==$past(edges));
                assert ((pending & $past(done & sources & ~rising))==$past(done & sources & ~rising));
            end
        end
    end
    for (genvar j=0;j<N;j=j+1) begin : order_check
        always @(posedge pclk) if (presetn) begin
            if (irq_id==j+1) assert (eligible[j] && rank_q[j]>threshold && rank_q[j]==best);
            if (eligible[j] && rank_q[j]>threshold) begin
                assert (irq && best>=rank_q[j]);
                if (best==rank_q[j]) assert (irq_id<=j+1);
            end
        end
    end
`endif
endmodule
